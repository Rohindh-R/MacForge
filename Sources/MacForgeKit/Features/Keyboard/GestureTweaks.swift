import AppKit
import Foundation

/// Turns scroll deltas into discrete steps.
///
/// A trackpad emits a stream of small deltas rather than notches, so raw deltas would
/// slam the volume from silent to full in one flick. Accumulating until a threshold is
/// crossed gives one step per perceptible movement.
public struct ScrollStepAccumulator {
  /// Delta that adds up to one step.
  public let threshold: Double

  private var accumulated: Double = 0

  public init(threshold: Double = 3) {
    self.threshold = threshold
  }

  /// Adds a delta and reports how many whole steps it completed.
  ///
  /// - Returns: Positive for up, negative for down, zero when still accumulating.
  public mutating func add(_ delta: Double) -> Int {
    accumulated += delta

    guard abs(accumulated) >= threshold else {
      return 0
    }
    let steps = Int(accumulated / threshold)
    accumulated -= Double(steps) * threshold
    return steps
  }

  /// Forgets a partial step, so a new gesture starts clean.
  public mutating func reset() {
    accumulated = 0
  }
}

/// `KEY-05` / `KEY-06` — Scroll over the menu bar to change volume or brightness.
///
/// The menu bar is the target because it is a strip of screen with no scrollable
/// content of its own, so a scroll there is unambiguous. Holding Shift switches to
/// brightness.
@MainActor
public final class MenuBarScrollControls: Tweak {
  public static let metadata = FeatureMetadata(
    id: "KEY-05",
    title: "Scroll the menu bar for volume",
    blurb: "Scroll over the menu bar to change volume, or hold ⇧ for brightness.",
    category: .keyboard,
    tags: [.highlight],
    permissions: [.inputMonitoring]
  )

  private static let scrollMask: CGEventMask = 1 << CGEventType.scrollWheel.rawValue

  private var accumulator = ScrollStepAccumulator()
  private var registered = false

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    accumulator.reset()
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: Self.scrollMask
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
    accumulator.reset()
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    guard Self.isInMenuBar(event.event.location) else {
      // Outside the menu bar the accumulator must not carry a partial step into the
      // next gesture.
      accumulator.reset()
      return .pass
    }

    let delta = Double(event.event.getIntegerValueField(.scrollWheelEventDeltaAxis1))
    let steps = accumulator.add(delta)
    guard steps != 0 else {
      return .swallow
    }

    if event.flags.contains(.maskShift) {
      Self.adjustBrightness(steps: steps)
    } else {
      Self.adjustVolume(steps: steps)
    }
    return .swallow
  }

  /// Whether a point is in the menu bar of whichever screen contains it.
  ///
  /// Event locations use a top-left origin while `NSScreen` uses bottom-left, which is
  /// why this compares against the gap between the screen frame and its visible frame
  /// rather than against a fixed height.
  static func isInMenuBar(_ location: CGPoint) -> Bool {
    guard let screen = NSScreen.screens.first(where: { screen in
      let flipped = CGRect(
        x: screen.frame.minX,
        y: 0,
        width: screen.frame.width,
        height: screen.frame.height
      )
      return flipped.contains(CGPoint(x: location.x, y: location.y))
    }) ?? NSScreen.main else {
      return false
    }

    let menuBarHeight = screen.frame.height - screen.visibleFrame.height
      - (screen.frame.height - screen.visibleFrame.maxY)
    let height = max(menuBarHeight, screen.frame.maxY - screen.visibleFrame.maxY)
    return location.y <= max(height, 1)
  }

  static func adjustVolume(steps: Int) {
    guard let current = try? AudioSystem.outputVolume() else {
      return
    }
    let target = min(max(current + Float(steps) * 0.0625, 0), 1)
    try? AudioSystem.setOutputVolume(target)
  }

  static func adjustBrightness(steps: Int) {
    // No public API sets display brightness, so the system keys are synthesised.
    let key: CGKeyCode = steps > 0 ? 144 : 145
    let source = CGEventSource(stateID: .combinedSessionState)
    for _ in 0 ..< abs(steps) {
      CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)?
        .post(tap: .cghidEventTap)
      CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)?
        .post(tap: .cghidEventTap)
    }
  }
}

/// `FIND-08` — Middle-click a Finder sidebar item to open it in a new tab.
@MainActor
public final class FinderMiddleClickOpensTab: Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-08",
    title: "Middle-click opens a new Finder tab",
    blurb: "Middle-clicking a sidebar item or folder opens it in a tab, as in a browser.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  private static let mask: CGEventMask = 1 << CGEventType.otherMouseDown.rawValue

  /// The middle button, as CoreGraphics numbers them.
  static let middleButton: Int64 = 2

  private var registered = false

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    try EventTapService.shared.register(id: Self.metadata.id.rawValue, mask: Self.mask) { event in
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
    guard event.frontmostBundleID == "com.apple.finder" else {
      return .pass
    }
    guard event.event.getIntegerValueField(.mouseEventButtonNumber) == middleButton else {
      return .pass
    }

    // Command-clicking a Finder item opens it in a new tab, so the middle click is
    // translated rather than reimplemented.
    FinderScripting.run("""
    tell application "System Events" to tell process "Finder"
      key down command
      click
      key up command
    end tell
    """)
    return .swallow
  }
}

/// `MEDIA-04` — Play a sound when a shortcut fires.
///
/// Confirms a shortcut worked when its effect is invisible, such as clearing the
/// clipboard.
@MainActor
public final class ShortcutFeedbackSound: Tweak {
  static let soundOption = "sound"

  public static let metadata = FeatureMetadata(
    id: "MEDIA-04",
    title: "Play a sound when a shortcut fires",
    blurb: "Confirms a shortcut worked, which matters when its effect is invisible.",
    category: .media,
    options: [
      FeatureOption(
        id: soundOption,
        title: "Sound",
        kind: .number(default: 0, range: 0 ... 3)
      )
    ]
  )

  /// System sounds, chosen for being short and unobtrusive.
  static let sounds = ["Tink", "Pop", "Submarine", "Purr"]

  public init() {}

  /// Whether the feedback sound is currently switched on.
  public private(set) static var isEnabled = false

  public func activate() throws {
    Self.isEnabled = true
    Self.chosenSound = Self.sounds[
      min(max(options.integer(Self.soundOption, default: 0), 0), Self.sounds.count - 1)
    ]
  }

  public func deactivate() {
    Self.isEnabled = false
  }

  private(set) static var chosenSound = "Tink"

  /// Plays the feedback sound, if the tweak is on.
  ///
  /// Called by the hotkey manager after an action runs, so a shortcut that failed
  /// does not sound the same as one that worked.
  public static func playIfEnabled() {
    guard isEnabled else {
      return
    }
    NSSound(named: chosenSound)?.play()
  }
}
