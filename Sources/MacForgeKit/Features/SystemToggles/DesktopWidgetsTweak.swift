import Foundation

/// `TOG-07` — Hide the widgets on the desktop.
///
/// macOS keeps widget visibility in two preferences, one for the normal desktop and one
/// for Stage Manager. Hiding widgets means setting both; writing only one leaves them
/// visible in the other mode. That is why this does not use ``DefaultsBackedTweak``,
/// which models a single preference.
@MainActor
public final class HideDesktopWidgets: Tweak {
  public static let metadata = FeatureMetadata(
    id: "TOG-07",
    title: "Hide desktop widgets",
    blurb: "Hides widgets on the desktop, in both the normal and Stage Manager layouts.",
    category: .systemToggles
  )

  private static let domain = SystemDefaults.Domain(
    "com.apple.WindowManager",
    restarts: "WindowManager"
  )
  private static let keys = ["StandardHideWidgets", "StageManagerHideWidgets"]

  public init() {}

  public func activate() throws {
    try MultiKeyDefaults.capture(Self.keys, in: Self.domain, featureID: Self.metadata.id)

    for key in Self.keys {
      try SystemDefaults.setBool(true, key: key, in: Self.domain)
    }
  }

  public func deactivate() {
    MultiKeyDefaults.restore(Self.keys, in: Self.domain, featureID: Self.metadata.id)
  }
}
