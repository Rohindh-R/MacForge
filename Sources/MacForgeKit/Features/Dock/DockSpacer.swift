import Foundation

/// `DOCK-09` — Add a blank gap to the Dock.
///
/// Spacers are ordinary Dock items with a tile type of `spacer-tile` and no contents.
/// They are removed the same way as any other Dock item, by dragging them out, so there
/// is nothing for MacForge to restore.
@MainActor
public final class AddDockSpacer: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "DOCK-09",
    title: "Add a Dock spacer",
    blurb: "Adds a blank gap to the Dock. Drag it out to remove it.",
    category: .dock,
    tags: [.highlight]
  )

  static let key = "persistent-apps"

  public init() {}

  public func perform() async throws {
    // Read, append, write back — so a failed read must not be mistaken for an empty
    // Dock. Treating nil as [] would replace every item in the Dock with one spacer,
    // and a Dock that has genuinely been emptied still reads as an empty array, not
    // as nothing at all.
    guard var items = SystemDefaults.array(Self.key, in: .dock) else {
      throw FeatureError.failed(
        reason: "MacForge could not read the Dock's contents, so it did not change them."
      )
    }
    items.append(Self.spacerTile())
    try SystemDefaults.setArray(items, key: Self.key, in: .dock)
  }

  /// The dictionary macOS uses to represent a small gap between Dock items.
  static func spacerTile() -> [String: Any] {
    ["tile-type": "spacer-tile", "tile-data": [String: Any]()]
  }
}
