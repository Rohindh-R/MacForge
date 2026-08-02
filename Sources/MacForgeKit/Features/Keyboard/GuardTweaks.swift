import AppKit
import Foundation

/// How a protected shortcut must be confirmed.
public enum ConfirmationStyle: Int, CaseIterable, Sendable {
  /// Press the shortcut twice in quick succession.
  case doubleTap = 0

  /// Hold the shortcut down for a moment.
  case pressAndHold = 1

  public var title: String {
    switch self {
    case .doubleTap: "Press twice"
    case .pressAndHold: "Press and hold"
    }
  }
}

/// Decides whether a guarded shortcut has been confirmed.
///
/// Kept free of timers and event taps so the rules can be tested by feeding it
/// timestamps rather than by actually holding keys down.
public struct ShortcutGuard {
  public let style: ConfirmationStyle

  /// How close together two presses must be, or how long a hold must last.
  public let window: TimeInterval

  private var lastPress: TimeInterval?
  private var holdStarted: TimeInterval?

  public init(style: ConfirmationStyle, window: TimeInterval = 0.4) {
    self.style = style
    self.window = window
  }

  /// Whether a press should be allowed through.
  public mutating func allows(pressAt now: TimeInterval) -> Bool {
    switch style {
    case .doubleTap:
      defer { lastPress = now }
      guard let previous = lastPress else {
        return false
      }
      // A second press well after the first is a fresh first press, not a confirm.
      return now - previous <= window

    case .pressAndHold:
      guard let started = holdStarted else {
        holdStarted = now
        return false
      }
      return now - started >= window
    }
  }

  /// Called when the keys are released, so a hold that was let go does not count.
  public mutating func release() {
    holdStarted = nil
  }

  /// Forgets any partial confirmation.
  public mutating func reset() {
    lastPress = nil
    holdStarted = nil
  }
}

/// Base for tweaks that intercept a shortcut everywhere rather than in one app.
@MainActor
public class GlobalKeyTweak {
  private var registered = false

  public required init() {}

  public var eventMask: CGEventMask {
    .keyboard
  }

  public func handle(_ event: TappedEvent) -> EventDisposition {
    .pass
  }

  public func startTapping(id: String) throws {
    guard !registered else {
      return
    }
    try EventTapService.shared.register(id: id, mask: eventMask) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func stopTapping(id: String) {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: id)
    registered = false
  }
}

/// `APP-03` / `APP-04` / `APP-05` — Make Command-Q harder to hit by accident.
@MainActor
public final class GuardQuitShortcut: GlobalKeyTweak, Tweak {
  static let styleOption = "style"

  public static let metadata = FeatureMetadata(
    id: "APP-03",
    title: "Prevent accidental quits",
    blurb: "Requires a deliberate ⌘Q — pressed twice, or held.",
    category: .apps,
    tags: [.highlight],
    permissions: [.inputMonitoring],
    options: [
      FeatureOption(
        id: styleOption,
        title: "Confirm by",
        kind: .number(default: 0, range: 0 ... 1)
      )
    ]
  )

  private var guardState = ShortcutGuard(style: .doubleTap)

  public func activate() throws {
    let raw = options.integer(Self.styleOption, default: 0)
    guardState = ShortcutGuard(style: ConfirmationStyle(rawValue: raw) ?? .doubleTap)
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    guardState.reset()
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.letterQ, event.hasExactly(.maskCommand) else {
      return .pass
    }

    // Finder cannot be quit anyway, and quitting MacForge should stay simple.
    let exempt = ["com.apple.finder", Bundle.main.bundleIdentifier]
    guard !exempt.contains(event.frontmostBundleID) else {
      return .pass
    }

    if event.type == .keyUp {
      guardState.release()
      return .swallow
    }

    let now = ProcessInfo.processInfo.systemUptime
    return guardState.allows(pressAt: now) ? .pass : .swallow
  }
}

/// `WIN-07` — Make Command-W harder to hit by accident.
@MainActor
public final class GuardCloseShortcut: GlobalKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "WIN-07",
    title: "Prevent accidental window closes",
    blurb: "Requires ⌘W twice in quick succession.",
    category: .windows,
    permissions: [.inputMonitoring]
  )

  private var guardState = ShortcutGuard(style: .doubleTap)

  public func activate() throws {
    guardState = ShortcutGuard(style: .doubleTap)
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    guardState.reset()
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.letterW, event.hasExactly(.maskCommand) else {
      return .pass
    }
    guard event.frontmostBundleID != Bundle.main.bundleIdentifier else {
      return .pass
    }

    if event.type == .keyUp {
      guardState.release()
      return .swallow
    }
    return guardState.allows(pressAt: ProcessInfo.processInfo.systemUptime) ? .pass : .swallow
  }
}

/// `APP-10` — Turn off the Command-Tab switcher.
@MainActor
public final class DisableAppSwitcher: GlobalKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "APP-10",
    title: "Disable the ⌘Tab switcher",
    blurb: "Stops ⌘Tab switching apps, for people who use something else.",
    category: .apps,
    permissions: [.inputMonitoring]
  )

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.tab else {
      return .pass
    }
    // Command-Tab and Shift-Command-Tab both drive the switcher.
    let isSwitcher = event.hasExactly(.maskCommand) || event.hasExactly([.maskCommand, .maskShift])
    return isSwitcher ? .swallow : .pass
  }
}

/// `KEY-01` — Turn Caps Lock into a Hyper key.
///
/// `hidutil` can only map one key to one key, so the four modifiers are synthesised
/// here instead: Caps Lock is swallowed and its state is added to whatever is typed
/// while it is held.
@MainActor
public final class HyperKey: GlobalKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "KEY-01",
    title: "Hyper key",
    blurb: "Caps Lock acts as ⌃⌥⇧⌘ while held, for shortcuts nothing else uses.",
    category: .keyboard,
    tags: [.highlight],
    permissions: [.inputMonitoring]
  )

  static let hyperFlags: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]

  private var isHeld = false

  override public var eventMask: CGEventMask {
    .keyboard | .flagsChanged
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    isHeld = false
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    if event.type == .flagsChanged {
      guard event.keyCode == Self.capsLockKeyCode else {
        return .pass
      }
      isHeld = event.flags.contains(.maskAlphaShift)
      // Swallowed so Caps Lock never actually toggles; using it as a modifier and as
      // a caps toggle at the same time is not possible.
      return .swallow
    }

    guard isHeld else {
      return .pass
    }
    // Rewriting in place rather than posting a new event keeps the keystroke's
    // timestamp and source, which apps use for autorepeat.
    event.event.flags = event.flags.union(Self.hyperFlags)
    return .pass
  }

  static let capsLockKeyCode: Int64 = 57
}

/// `MEDIA-05` — Mute the microphone while typing.
@MainActor
public final class MuteMicWhileTyping: GlobalKeyTweak, Tweak {
  static let releaseOption = "release"

  public static let metadata = FeatureMetadata(
    id: "MEDIA-05",
    title: "Mute the microphone while typing",
    blurb: "Silences keyboard noise on calls, unmuting shortly after you stop.",
    category: .media,
    tags: [.highlight],
    permissions: [.inputMonitoring],
    options: [
      FeatureOption(
        id: releaseOption,
        title: "Unmute after",
        kind: .duration(default: 2, choices: [1, 2, 3, 5])
      )
    ]
  )

  private var wasMutedBeforeTyping: Bool?
  private var unmuteWork: DispatchWorkItem?

  override public var eventMask: CGEventMask {
    .keyDown
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    unmuteWork?.cancel()
    unmuteWork = nil
    // Never leave the microphone muted because the tweak was switched off mid-sentence.
    restoreIfNeeded()
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    muteAndScheduleRestore()
    // Never swallows: this listens, it does not intercept.
    return .pass
  }

  private func muteAndScheduleRestore() {
    guard let device = try? AudioSystem.defaultDevice(.input) else {
      return
    }

    if wasMutedBeforeTyping == nil {
      // Remember the state from before the first keystroke, so a user who was
      // already muted is not unmuted when typing stops.
      wasMutedBeforeTyping = AudioSystem.isMuted(device, .input) ?? false
      try? AudioSystem.setMuted(true, device: device, .input)
    }

    unmuteWork?.cancel()
    let work = DispatchWorkItem { [weak self] in
      MainActor.assumeIsolated { self?.restoreIfNeeded() }
    }
    unmuteWork = work

    let delay = TimeInterval(options.integer(Self.releaseOption, default: 2))
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  private func restoreIfNeeded() {
    guard let previous = wasMutedBeforeTyping,
          let device = try? AudioSystem.defaultDevice(.input)
    else {
      return
    }
    try? AudioSystem.setMuted(previous, device: device, .input)
    wasMutedBeforeTyping = nil
  }
}
