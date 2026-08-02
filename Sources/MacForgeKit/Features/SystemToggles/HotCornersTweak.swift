import Foundation

/// `TOG-08` — Turn off every hot corner.
///
/// Disables by *removing* the corner preferences rather than writing a "no action"
/// constant. A corner with no preference set does nothing — that is the state an
/// unconfigured Mac is in — so removal is the behaviour macOS itself defines, with no
/// dependence on an undocumented magic number. The original assignments are recorded
/// and put back when the tweak is switched off.
@MainActor
public final class DisableHotCorners: Tweak {
  public static let metadata = FeatureMetadata(
    id: "TOG-08",
    title: "Disable hot corners",
    blurb: "Stops the screen corners triggering anything, without forgetting your setup.",
    category: .systemToggles
  )

  private static let domain = SystemDefaults.Domain.dock

  /// Both the action and its required modifier, for all four corners. Leaving the
  /// modifier behind would restore a corner that fires only with a modifier held.
  private static let keys = [
    "wvous-tl-corner", "wvous-tr-corner", "wvous-bl-corner", "wvous-br-corner",
    "wvous-tl-modifier", "wvous-tr-modifier", "wvous-bl-modifier", "wvous-br-modifier"
  ]

  public init() {}

  public func activate() throws {
    try MultiKeyDefaults.capture(Self.keys, in: Self.domain, featureID: Self.metadata.id)

    for key in Self.keys {
      try SystemDefaults.remove(key: key, in: Self.domain)
    }
  }

  public func deactivate() {
    MultiKeyDefaults.restore(Self.keys, in: Self.domain, featureID: Self.metadata.id)
  }
}
