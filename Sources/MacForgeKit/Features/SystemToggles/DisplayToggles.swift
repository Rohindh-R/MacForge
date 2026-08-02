import AppKit
import Foundation

/// `TOG-05` — Turn the grayscale colour filter on or off.
@MainActor
public final class ToggleGrayscale: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-05",
    title: "Toggle grayscale",
    blurb: "Drains the colour from the display, which helps when proofing contrast.",
    category: .systemToggles,
    tags: [.fragile]
  )

  public init() {}

  public func perform() async throws {
    guard PrivateDisplayAPI.grayscaleSupported else {
      throw FeatureError.unsupported(reason: "grayscale cannot be reached on this macOS version")
    }
    try PrivateDisplayAPI.setGrayscale(!PrivateDisplayAPI.isGrayscaleEnabled())
  }
}

/// `TOG-02` — Turn Night Shift on or off.
@MainActor
public final class ToggleNightShift: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-02",
    title: "Toggle Night Shift",
    blurb: "Warms the display colour without opening System Settings.",
    category: .systemToggles,
    tags: [.highlight, .fragile]
  )

  /// Tracked here because reading the state back needs a struct-out call that is far
  /// more fragile than the setter; a wrong reading would toggle the wrong way.
  private static var isOn = false

  public init() {}

  public func perform() async throws {
    guard PrivateDisplayAPI.nightShiftSupported else {
      throw FeatureError.unsupported(reason: "Night Shift is not available on this Mac")
    }
    Self.isOn.toggle()
    try PrivateDisplayAPI.setNightShift(Self.isOn)
  }
}

/// `TOG-03` — Turn True Tone on or off.
@MainActor
public final class ToggleTrueTone: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-03",
    title: "Toggle True Tone",
    blurb: "Switches the display's colour adaptation on or off.",
    category: .systemToggles,
    tags: [.fragile]
  )

  public init() {}

  public func perform() async throws {
    guard PrivateDisplayAPI.trueToneSupported else {
      throw FeatureError.unsupported(reason: "True Tone is not available on this display")
    }
    try PrivateDisplayAPI.setTrueTone(!PrivateDisplayAPI.isTrueToneEnabled())
  }
}

/// `TOG-04` — Turn Low Power Mode on or off.
///
/// `pmset` needs root to change it, so this asks for an administrator password. The
/// current state is readable without one.
@MainActor
public final class ToggleLowPowerMode: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-04",
    title: "Toggle Low Power Mode",
    blurb: "Switches Low Power Mode. Asks for your administrator password.",
    category: .systemToggles,
    permissions: [.automation]
  )

  public init() {}

  public func perform() async throws {
    let enabled = Self.isEnabled()
    let script = """
    do shell script "pmset -a lowpowermode \(enabled ? 0 : 1)" with administrator privileges
    """
    do {
      try AppleScriptRunner.run(script)
    } catch let error as FeatureError {
      // Cancelling the password prompt is a choice, not a failure.
      if case let .failed(reason) = error, reason.contains("-128") {
        return
      }
      throw error
    }
  }

  /// Reads the current setting from `pmset`.
  static func isEnabled() -> Bool {
    guard let output = try? Shell.run("/usr/bin/pmset", ["-g"]) else {
      return false
    }
    return parseLowPowerMode(output) ?? false
  }

  /// Extracts the low power mode flag from `pmset -g` output.
  ///
  /// Parsed rather than pattern-matched loosely: the output lists many settings and a
  /// substring search would match the wrong line.
  static func parseLowPowerMode(_ output: String) -> Bool? {
    for line in output.split(separator: "\n") {
      let fields = line.split(separator: " ", omittingEmptySubsequences: true)
      guard fields.count >= 2, fields[0] == "lowpowermode" else {
        continue
      }
      return fields[1] == "1"
    }
    return nil
  }
}

/// `UTIL-28` — Turn Stage Manager on or off.
@MainActor
public final class ToggleStageManager: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-28",
    title: "Toggle Stage Manager",
    blurb: "Switches Stage Manager without going through Control Centre.",
    category: .utilities,
    tags: [.fragile]
  )

  static let domain = SystemDefaults.Domain("com.apple.WindowManager", restarts: "WindowManager")
  static let key = "GloballyEnabled"

  public init() {}

  public func perform() async throws {
    let enabled = SystemDefaults.bool(Self.key, in: Self.domain, default: false)
    try SystemDefaults.setBool(!enabled, key: Self.key, in: Self.domain)
  }
}

/// `UTIL-16` — Switch Spaces without the sliding animation.
@MainActor
public final class InstantSpaceSwitching: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-16",
    title: "Switch Spaces instantly",
    blurb: "Removes the sliding animation when moving between Spaces.",
    category: .utilities,
    tags: [.fragile]
  )

  public static let domain = SystemDefaults.Domain.dock
  public static let key = "workspaces-swoosh-animation-off"

  public init() {}
}

/// `UTIL-26` — Use an accent colour the Appearance settings do not offer.
///
/// System Settings shows eight swatches, but the preference accepts values outside
/// that range which macOS still renders.
@MainActor
public final class HiddenAccentColor: Tweak {
  static let colorOption = "color"

  public static let metadata = FeatureMetadata(
    id: "UTIL-26",
    title: "Use a hidden accent colour",
    blurb: "Applies an accent colour that System Settings does not offer.",
    category: .utilities,
    tags: [.fragile],
    options: [
      FeatureOption(
        id: colorOption,
        title: "Colour",
        kind: .number(default: 8, range: 8 ... 11)
      )
    ]
  )

  static let key = "AppleAccentColor"
  private static let domain = SystemDefaults.Domain.global

  public init() {}

  public func activate() throws {
    let prior = SystemDefaults.rawValue(Self.key, in: Self.domain)
    guard prior != .unsupported else {
      throw FeatureError.failed(reason: "The accent colour is set to something unrecognised.")
    }
    recorder.captureIfNeeded(prior)

    let value = options.integer(Self.colorOption, default: 8)
    try SystemDefaults.setInt(value, key: Self.key, in: Self.domain)
  }

  public func deactivate() {
    let state = recorder
    defer { state.clear() }
    guard let prior = state.recorded() else {
      return
    }
    try? SystemDefaults.restore(prior, key: Self.key, in: Self.domain)
  }

  var recorder: TweakStateRecorder {
    TweakStateRecorder(featureID: Self.metadata.id)
  }
}
