import AppKit
import Foundation

/// What clicking an already-active app's Dock icon should do.
public enum DockClickBehaviour: Int, CaseIterable, Sendable {
  case hideApp = 0
  case minimizeWindows = 1
  case cycleWindows = 2

  public var title: String {
    switch self {
    case .hideApp: "Hide the app"
    case .minimizeWindows: "Minimize its windows"
    case .cycleWindows: "Cycle its windows"
    }
  }
}

/// Decides what a Dock click means.
///
/// Pure so the rules can be tested without a Dock: the interesting cases are all about
/// which combination of item state and modifiers should be intercepted, and none of
/// them need a real click.
public enum DockClickDecision: Equatable, Sendable {
  /// Let the Dock handle it.
  case passThrough

  case hideApp
  case minimizeWindows
  case cycleWindows
  case quitApp
  case openNewWindow
  case revealFolder

  /// - Parameters:
  ///   - isFrontmost: Whether the clicked app is already the active one. Clicking an
  ///     inactive app should always just activate it, which is what the Dock does.
  ///   - isMiddleClick: Middle-click carries the quit behaviour.
  public static func decide(
    item: DockItem,
    isFrontmost: Bool,
    isMiddleClick: Bool,
    shiftHeld: Bool,
    behaviour: DockClickBehaviour
  ) -> DockClickDecision {
    if item.isFolder {
      return .revealFolder
    }
    guard item.isApplication else {
      return .passThrough
    }

    if isMiddleClick {
      // Middle-click on a running app quits it; on a stopped one there is nothing
      // to quit and the Dock's own launch behaviour is right.
      return item.isRunning ? .quitApp : .passThrough
    }

    if shiftHeld, item.isRunning {
      return .openNewWindow
    }

    // Clicking an app that is not in front means "bring it forward", which the Dock
    // already does correctly. Only a click on the active app is reinterpreted.
    guard item.isRunning, isFrontmost else {
      return .passThrough
    }

    switch behaviour {
    case .hideApp: return .hideApp
    case .minimizeWindows: return .minimizeWindows
    case .cycleWindows: return .cycleWindows
    }
  }
}

/// `DOCK-01` / `DOCK-02` / `DOCK-03` / `DOCK-04` / `DOCK-08` / `DOCK-10` —
/// Reinterpret clicks on Dock icons.
///
/// The Dock publishes its items as accessibility elements complete with positions, so a
/// click can be attributed to an item rather than guessed at from coordinates.
@MainActor
public final class DockClickBehaviours: Tweak {
  static let behaviourOption = "behaviour"

  public static let metadata = FeatureMetadata(
    id: "DOCK-01",
    title: "Reinterpret Dock icon clicks",
    blurb: "Clicking the active app hides, minimizes, or cycles it. ⇧-click opens a "
      + "new window; middle-click quits.",
    category: .dock,
    tags: [.highlight, .fragile, .windowsSwitcher],
    permissions: [.inputMonitoring, .accessibility],
    options: [
      FeatureOption(
        id: behaviourOption,
        title: "Clicking the active app",
        kind: .number(default: 0, range: 0 ... 2)
      )
    ]
  )

  private static let mask: CGEventMask =
    (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.otherMouseDown.rawValue)

  private var registered = false
  private var cycleIndex = 0

  public init() {}

  var behaviour: DockClickBehaviour {
    DockClickBehaviour(rawValue: options.integer(Self.behaviourOption, default: 0)) ?? .hideApp
  }

  public func activate() throws {
    guard !registered else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: Self.mask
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
    registered = false
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    let location = event.event.location

    // Most clicks are nowhere near the Dock, and asking Accessibility about every one
    // would put a round trip in the mouse path.
    guard let item = DockAccess.item(at: location) else {
      return .pass
    }

    let app = DockAccess.runningApplication(for: item)
    let isFrontmost = app?.processIdentifier
      == NSWorkspace.shared.frontmostApplication?.processIdentifier
    let isMiddle = event.type == .otherMouseDown
      && event.event.getIntegerValueField(.mouseEventButtonNumber) == 2

    let decision = DockClickDecision.decide(
      item: item,
      isFrontmost: isFrontmost,
      isMiddleClick: isMiddle,
      shiftHeld: event.flags.contains(.maskShift),
      behaviour: behaviour
    )

    return apply(decision, item: item, app: app)
  }

  private func apply(
    _ decision: DockClickDecision,
    item: DockItem,
    app: NSRunningApplication?
  ) -> EventDisposition {
    switch decision {
    case .passThrough:
      return .pass
    case .revealFolder:
      return Self.revealFolder(named: item.title)
    case .hideApp:
      app?.hide()
      return app == nil ? .pass : .swallow
    case .minimizeWindows:
      return Self.minimizeWindows(of: app)
    case .cycleWindows:
      return cycleWindows(of: app)
    case .quitApp:
      app?.terminate()
      return app == nil ? .pass : .swallow
    case .openNewWindow:
      return Self.openNewWindow(of: app)
    }
  }

  /// Reveals a Dock folder rather than opening its stack.
  ///
  /// A Dock folder is usually a shortcut to somewhere, and the stack hides how many
  /// items are really in it.
  private static func revealFolder(named title: String) -> EventDisposition {
    guard !title.isEmpty else {
      return .pass
    }
    let candidates = [
      FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(title),
      URL(fileURLWithPath: "/\(title)")
    ]
    guard let folder = candidates.first(where: { FolderHousekeeping.isDirectory($0) }) else {
      return .pass
    }
    NSWorkspace.shared.activateFileViewerSelecting([folder])
    return .swallow
  }

  private static func minimizeWindows(of app: NSRunningApplication?) -> EventDisposition {
    guard let app else {
      return .pass
    }
    for window in AXAccess.windows(ofPID: app.processIdentifier, includingMinimized: false) {
      window.setMinimized(true)
    }
    return .swallow
  }

  private func cycleWindows(of app: NSRunningApplication?) -> EventDisposition {
    guard let app else {
      return .pass
    }
    let windows = AXAccess.windows(ofPID: app.processIdentifier, includingMinimized: false)
    guard windows.count > 1 else {
      return .pass
    }
    cycleIndex = (cycleIndex + 1) % windows.count
    AXAccess.raise(windows[cycleIndex])
    return .swallow
  }

  private static func openNewWindow(of app: NSRunningApplication?) -> EventDisposition {
    guard let app, let url = app.bundleURL else {
      return .pass
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.createsNewApplicationInstance = false
    configuration.activates = true
    NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    return .swallow
  }
}

/// `WIN-08` — Show the poof animation when a window closes.
///
/// Purely cosmetic, and the only feature here whose whole purpose is to be seen.
@MainActor
public final class PoofOnWindowClose: Tweak {
  public static let metadata = FeatureMetadata(
    id: "WIN-08",
    title: "Poof when a window closes",
    blurb: "Plays the disappearing-item puff of smoke when you close a window.",
    category: .windows,
    permissions: [.inputMonitoring]
  )

  private var registered = false

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    try EventTapService.shared.register(id: Self.metadata.id.rawValue, mask: .keyDown) { event in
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
    guard event.keyCode == KeyCode.letterW, event.hasExactly(.maskCommand) else {
      return .pass
    }
    // Never swallows: the window really should close. The animation is played at the
    // pointer, which is where the eye already is.
    showPoof(at: NSEvent.mouseLocation)
    return .pass
  }

  /// Plays the puff of smoke at a screen point.
  ///
  /// Apple deprecated `NSAnimationEffect` in favour of `NSCursor.disappearingItemCursor`,
  /// which is a *cursor* rather than an animation and cannot do this. The API still
  /// works and there is no replacement, so the deprecation is acknowledged here rather
  /// than suppressed project-wide.
  /// The AppKit symbol that draws the effect.
  ///
  /// Called through `dlsym` rather than the Swift overlay. Apple deprecated
  /// `NSAnimationEffect` in favour of `NSCursor.disappearingItemCursor`, which is a
  /// cursor rather than an animation and cannot do this. The C function is public and
  /// still present; going straight to it keeps the deprecation from spreading up
  /// through every caller.
  private typealias ShowAnimationEffect = @convention(c) (
    UInt, NSPoint, NSSize, AnyObject?, Selector?, UnsafeMutableRawPointer?
  ) -> Void

  /// The `poof` effect's documented raw value.
  static let poofEffect: UInt = 10

  static func showPoof(at point: NSPoint) {
    guard let handle = dlopen(nil, RTLD_LAZY),
          let symbol = dlsym(handle, "NSShowAnimationEffect")
    else {
      return
    }
    let show = unsafeBitCast(symbol, to: ShowAnimationEffect.self)
    show(poofEffect, point, NSSize(width: 64, height: 64), nil, nil, nil)
  }
}
