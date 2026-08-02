import Foundation

/// `DOCK-11` — Dim the icons of hidden apps in the Dock.
@MainActor
public final class DimHiddenAppsInDock: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "DOCK-11",
    title: "Dim hidden apps in the Dock",
    blurb: "Shows the icons of hidden apps translucently so you can tell them apart.",
    category: .dock,
    tags: [.highlight]
  )

  public static let domain = SystemDefaults.Domain.dock
  public static let key = "showhidden"

  public init() {}
}

/// `DOCK-13` — Disable the delay before the Dock shows.
///
/// Only has an effect when the Dock is set to hide automatically.
@MainActor
public final class RemoveDockShowDelay: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "DOCK-13",
    title: "Remove the Dock's show delay",
    blurb: "Makes an auto-hidden Dock appear instantly instead of after a pause.",
    category: .dock,
    tags: [.highlight]
  )

  public static let domain = SystemDefaults.Domain.dock

  /// This one is a duration rather than a flag, so it overrides the protocol's
  /// boolean write with a numeric one. Restoration is unchanged: the recorder keeps
  /// the original float, so a user's own delay comes back as a float.
  public static let key = "autohide-delay"

  public init() {}

  public func activate() throws {
    try capturePriorValue()
    try SystemDefaults.setDouble(0, key: Self.key, in: Self.domain)
  }
}
