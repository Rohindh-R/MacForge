import Foundation

/// `SHOT-02` — Show the floating thumbnail after taking a screenshot.
@MainActor
public final class ShowScreenshotThumbnail: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "SHOT-02",
    title: "Show the screenshot preview",
    blurb: "Shows the floating thumbnail after a capture so you can mark it up.",
    category: .screenshots
  )

  public static let domain = SystemDefaults.Domain.screenCapture
  public static let key = "show-thumbnail"

  public init() {}
}

/// `SHOT-03` — Hide the mouse pointer in screenshots.
@MainActor
public final class HidePointerInScreenshots: DefaultsBackedTweak {
  public static let metadata = FeatureMetadata(
    id: "SHOT-03",
    title: "Hide the pointer in screenshots",
    blurb: "Leaves the mouse pointer out of timed and window captures.",
    category: .screenshots
  )

  public static let domain = SystemDefaults.Domain.screenCapture
  public static let key = "showsCursor"

  /// The preference is phrased positively, so hiding the pointer means writing false.
  public static let activeValue = false

  public init() {}
}
