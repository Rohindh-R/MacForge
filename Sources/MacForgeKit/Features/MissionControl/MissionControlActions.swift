import AppKit
import ApplicationServices
import Foundation

/// What a key press means for the window under the pointer in Mission Control.
public enum MissionControlOperation: Equatable, Sendable {
  case close
  case minimize
  case hideApp
  case quitApp

  /// The operation a Command-key combination asks for, if it asks for one.
  ///
  /// The same combinations the window itself would answer to, so nothing new has to be
  /// learnt: Mission Control simply stops swallowing them.
  public static func forKeyCode(_ keyCode: Int64) -> MissionControlOperation? {
    switch keyCode {
    case KeyCode.letterW: .close
    case KeyCode.letterM: .minimize
    case KeyCode.letterH: .hideApp
    case KeyCode.letterQ: .quitApp
    default: nil
    }
  }
}

/// `MC-01` / `MC-02` / `MC-03` / `MC-04` — Act on a window without leaving Mission
/// Control.
///
/// Mission Control shows every window at once and then makes you pick one, leave, and
/// deal with it. This lets the tidying happen there: point at a window and close it,
/// minimize it, or send its whole app away.
@MainActor
public final class MissionControlWindowActions: Tweak {
  public static let metadata = FeatureMetadata(
    id: "MC-01",
    title: "Act on windows from Mission Control",
    blurb: "Point at a window in Mission Control and press ⌘W to close it, ⌘M to "
      + "minimize it, ⌘H to hide its app, or ⌘Q to quit.",
    category: .missionControl,
    tags: [.highlight, .fragile],
    permissions: [.inputMonitoring, .accessibility]
  )

  private var registered = false

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: .keyDown
    ) { event in
      Self.handle(event)
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    registered = false
  }

  static func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.hasExactly(.maskCommand),
          let operation = MissionControlOperation.forKeyCode(event.keyCode)
    else {
      return .pass
    }
    // Asked in cheapening order: the flags rule out almost every keystroke without a
    // round trip, and only then is the Dock's tree walked.
    guard MissionControlAccess.isShowing,
          let index = MissionControlAccess.tileIndex(at: event.event.location),
          let window = MissionControlAccess.window(forTileAt: index)
    else {
      return .pass
    }

    apply(operation, to: window)
    return .swallow
  }

  static func apply(_ operation: MissionControlOperation, to window: AXWindow) {
    switch operation {
    case .close:
      _ = window.press(.close)
    case .minimize:
      window.setMinimized(true)
    case .hideApp:
      NSRunningApplication(processIdentifier: window.ownerPID)?.hide()
    case .quitApp:
      NSRunningApplication(processIdentifier: window.ownerPID)?.terminate()
    }
  }
}

/// `MC-05` — Move between Mission Control's windows with the arrow keys.
///
/// Mission Control draws no selection of its own and answers to no arrow key, so both
/// halves are supplied here: the arrows move a highlight MacForge draws over the tiles,
/// and Return opens whatever it is on.
@MainActor
public final class MissionControlArrowKeys: Tweak {
  public static let metadata = FeatureMetadata(
    id: "MC-05",
    title: "Move around Mission Control with the arrow keys",
    blurb: "Highlights a window in Mission Control and steps between them with the "
      + "arrow keys; Return opens the highlighted one.",
    category: .missionControl,
    tags: [.fragile],
    permissions: [.inputMonitoring, .accessibility]
  )

  private var registered = false
  private let highlight = TileHighlight()

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: .keyDown
    ) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    highlight.hide()
    registered = false
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.hasExactly([]) else {
      return .pass
    }
    let isReturn = event.keyCode == KeyCode.returnKey || event.keyCode == KeyCode.keypadEnter
    guard isReturn || SpatialDirection.forKeyCode(event.keyCode) != nil else {
      return .pass
    }
    guard MissionControlAccess.isShowing else {
      highlight.hide()
      return .pass
    }

    let tiles = MissionControlAccess.tiles()
    guard !tiles.isEmpty else {
      return .pass
    }

    if isReturn {
      guard let selected = selection(among: tiles, pointer: event.event.location) else {
        return .pass
      }
      highlight.hide()
      MissionControlAccess.press(tileAt: selected)
      return .swallow
    }

    guard let direction = SpatialDirection.forKeyCode(event.keyCode) else {
      return .pass
    }
    move(direction, among: tiles, pointer: event.event.location)
    return .swallow
  }

  /// Which tile the next key press applies to.
  ///
  /// The pointer is the selection. Mission Control already highlights nothing and
  /// already opens whatever is clicked, so keeping the two in step means the arrow keys
  /// and the mouse never disagree about what is selected.
  private func selection(among tiles: [WindowShape], pointer: CGPoint) -> Int? {
    MissionControlAccess.tileIndex(at: pointer) ?? SpatialNavigation.nearest(
      to: pointer,
      tiles: tiles
    )
  }

  private func move(_ direction: SpatialDirection, among tiles: [WindowShape], pointer: CGPoint) {
    // With the pointer on empty space the first press lands somewhere sensible rather
    // than doing nothing.
    let target = if let current = MissionControlAccess.tileIndex(at: pointer) {
      SpatialNavigation.neighbour(
        from: tiles[current].centre,
        tiles: tiles,
        direction: direction
      )
    } else {
      SpatialNavigation.nearest(to: pointer, tiles: tiles)
    }

    guard let target, tiles.indices.contains(target) else {
      return
    }
    CGWarpMouseCursorPosition(tiles[target].centre)
    highlight.show(around: tiles[target].frame)
  }
}

/// The ring MacForge draws around the selected Mission Control tile.
///
/// Mission Control sits above every ordinary window, so the highlight is a borderless
/// window at the screen saver level, which is the lowest level found to clear it.
@MainActor
final class TileHighlight {
  private var window: NSWindow?

  /// Frames arrive in top-left screen coordinates and windows are placed in Cocoa's
  /// bottom-left ones, so the origin is flipped against the main screen.
  func show(around frame: CGRect) {
    guard let screen = NSScreen.screens.first else {
      return
    }
    let flipped = NSRect(
      x: frame.minX,
      y: screen.frame.height - frame.maxY,
      width: frame.width,
      height: frame.height
    )

    let window = window ?? makeWindow()
    self.window = window
    window.setFrame(flipped.insetBy(dx: -Self.ringInset, dy: -Self.ringInset), display: true)
    window.orderFrontRegardless()
  }

  func hide() {
    window?.orderOut(nil)
  }

  /// How far outside the tile the ring is drawn, so it frames rather than covers.
  static let ringInset: CGFloat = 6

  private func makeWindow() -> NSWindow {
    let window = NSWindow(
      contentRect: .zero,
      styleMask: .borderless,
      backing: .buffered,
      defer: false
    )
    window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
    window.backgroundColor = .clear
    window.isOpaque = false
    window.hasShadow = false
    // Clicks must still reach the tile underneath, and the ring must survive the space
    // switch that ends Mission Control.
    window.ignoresMouseEvents = true
    window.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle
    ]
    window.contentView = TileHighlightView()
    return window
  }
}

/// Draws the ring itself.
final class TileHighlightView: NSView {
  override func draw(_ dirtyRect: NSRect) {
    let inset = TileHighlight.ringInset
    let path = NSBezierPath(
      roundedRect: bounds.insetBy(dx: inset / 2, dy: inset / 2),
      xRadius: 10,
      yRadius: 10
    )
    path.lineWidth = inset
    NSColor.controlAccentColor.setStroke()
    path.stroke()
  }
}
