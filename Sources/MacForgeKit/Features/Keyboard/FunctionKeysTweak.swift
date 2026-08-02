import Foundation

/// `KEY-11` — Use F1–F12 as standard function keys.
///
/// Writes the global domain, so the media keys become the shifted behaviour and need
/// `fn` to reach.
@MainActor
public final class UseStandardFunctionKeys: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "KEY-11",
    title: "Use F1–F12 as function keys",
    blurb: "Makes the top row act as function keys, with fn for brightness and volume.",
    category: .keyboard,
    tags: [.windowsSwitcher]
  )

  public static let domain = SystemDefaults.Domain.global
  public static let key = "com.apple.keyboard.fnState"

  public init() {}
}
