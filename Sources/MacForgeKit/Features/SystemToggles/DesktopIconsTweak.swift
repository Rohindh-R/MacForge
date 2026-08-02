import Foundation

/// `TOG-06` — Hide the icons on the desktop.
@MainActor
public final class HideDesktopIcons: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "TOG-06",
    title: "Hide desktop icons",
    blurb: "Clears the desktop without moving or deleting anything on it.",
    category: .systemToggles,
    tags: [.highlight]
  )

  public static let domain = SystemDefaults.Domain.finder
  public static let key = "CreateDesktop"

  /// The preference asks whether to draw the desktop, so hiding means writing false.
  public static let activeValue = false

  public init() {}
}
