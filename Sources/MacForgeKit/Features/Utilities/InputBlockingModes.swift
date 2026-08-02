import AppKit
import Foundation

/// `UTIL-04` — Counts the escape sequence that leaves an input-blocking mode.
///
/// Six presses of Command, which nothing else produces by accident, and which a
/// blocked keyboard can still send.
///
/// Six presses of the same modifier, because it is a sequence nothing produces by
/// accident and one a cat walking on a keyboard will not stumble into.
public struct EscapeSequenceDetector {
  public static let requiredPresses = 6

  /// How long the whole sequence may take.
  public let window: TimeInterval

  private var presses: [TimeInterval] = []

  public init(window: TimeInterval = 3) {
    self.window = window
  }

  /// Records a press and reports whether the sequence is complete.
  public mutating func record(pressAt now: TimeInterval) -> Bool {
    presses.append(now)
    // Drop presses that fell outside the window, so a slow accumulation over minutes
    // never adds up to an escape.
    presses.removeAll { now - $0 > window }

    guard presses.count >= Self.requiredPresses else {
      return false
    }
    presses.removeAll()
    return true
  }

  public mutating func reset() {
    presses.removeAll()
  }
}

/// How a blocking mode asks to be switched off after the escape sequence.
///
/// A holder rather than static properties on the modes: a `nonisolated(unsafe) static
/// var` is the only other way to store this, and it needs no unsafety here.
@MainActor
public final class InputBlockingEscapeRoutes {
  public static let shared = InputBlockingEscapeRoutes()

  public var turnOffCatMode: (() -> Void)?
  public var turnOffCleaningMode: (() -> Void)?

  private init() {}
}

/// Shared behaviour for the two modes that stop input reaching anything.
@MainActor
public class InputBlockingTweak {
  private var registered = false
  private var detector = EscapeSequenceDetector()
  private var wasCommandDown = false

  public required init() {}

  /// Whether the screen is blacked out as well as input blocked.
  public var blacksOutScreen: Bool {
    false
  }

  private var overlays: [NSWindow] = []

  public func startBlocking(id: String) throws {
    guard !registered else {
      return
    }
    detector.reset()

    try EventTapService.shared.register(
      id: id,
      mask: .keyboard | .flagsChanged | .otherMouse | CGEventMask.mouseAndScroll
    ) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true

    if blacksOutScreen {
      showOverlays()
    }
  }

  public func stopBlocking(id: String) {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: id)
    registered = false
    detector.reset()
    hideOverlays()
  }

  /// Called when the escape sequence completes. Subclasses turn themselves off.
  public var onEscape: (() -> Void)?

  private func handle(_ event: TappedEvent) -> EventDisposition {
    if event.type == .flagsChanged {
      let isCommandDown = event.flags.contains(.maskCommand)
      // Count on the press edge only, or holding the key would escape instantly.
      if isCommandDown, !wasCommandDown {
        wasCommandDown = true
        if detector.record(pressAt: ProcessInfo.processInfo.systemUptime) {
          onEscape?()
        }
      } else if !isCommandDown {
        wasCommandDown = false
      }
    }
    // Everything is swallowed, which is the whole point of the mode.
    return .swallow
  }

  private func showOverlays() {
    for screen in NSScreen.screens {
      let window = NSWindow(
        contentRect: screen.frame,
        styleMask: [.borderless],
        backing: .buffered,
        defer: false,
        screen: screen
      )
      window.backgroundColor = .black
      window.level = .screenSaver
      window.ignoresMouseEvents = false
      window.orderFrontRegardless()
      overlays.append(window)
    }
  }

  private func hideOverlays() {
    for window in overlays {
      window.orderOut(nil)
    }
    overlays.removeAll()
  }
}

public extension CGEventMask {
  /// Mouse movement, clicks, and scrolling.
  static var mouseAndScroll: CGEventMask {
    (1 << CGEventType.leftMouseDown.rawValue)
      | (1 << CGEventType.leftMouseUp.rawValue)
      | (1 << CGEventType.rightMouseDown.rawValue)
      | (1 << CGEventType.rightMouseUp.rawValue)
      | (1 << CGEventType.mouseMoved.rawValue)
      | (1 << CGEventType.scrollWheel.rawValue)
  }
}

/// `UTIL-03` — Ignore input without changing what is on screen.
///
/// For wiping a keyboard, or for a cat.
@MainActor
public final class CatMode: InputBlockingTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-03",
    title: "Cat Mode",
    blurb: "Ignores the keyboard and trackpad. Press ⌘ six times to leave.",
    category: .utilities,
    tags: [.highlight],
    permissions: [.inputMonitoring]
  )

  public func activate() throws {
    onEscape = { InputBlockingEscapeRoutes.shared.turnOffCatMode?() }
    try startBlocking(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopBlocking(id: Self.metadata.id.rawValue)
  }
}

/// `UTIL-02` — Ignore input and black out the screen.
@MainActor
public final class CleaningMode: InputBlockingTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-02",
    title: "Cleaning Mode",
    blurb: "Blacks out the screen and ignores input. Press ⌘ six times to leave.",
    category: .utilities,
    tags: [.highlight],
    permissions: [.inputMonitoring]
  )

  override public var blacksOutScreen: Bool {
    true
  }

  public func activate() throws {
    onEscape = { InputBlockingEscapeRoutes.shared.turnOffCleaningMode?() }
    try startBlocking(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopBlocking(id: Self.metadata.id.rawValue)
  }
}
