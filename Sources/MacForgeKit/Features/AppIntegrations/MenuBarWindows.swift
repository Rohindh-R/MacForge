import Foundation

/// `APPX-04` — Open the Passwords menu bar window.
@MainActor
public final class ShowPasswordsMenuBar: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APPX-04",
    title: "Open the Passwords menu bar window",
    blurb: "Drops down the Passwords menu bar item, which macOS gives no shortcut of "
      + "its own.",
    category: .appIntegrations,
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try MenuBarExtras.press(.passwords)
  }
}

/// `APPX-05` — Open the Weather menu bar window.
@MainActor
public final class ShowWeatherMenuBar: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APPX-05",
    title: "Open the Weather menu bar window",
    blurb: "Drops down the Weather menu bar item without reaching for the pointer.",
    category: .appIntegrations,
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try MenuBarExtras.press(.weather)
  }
}

/// `APPX-06` — Open the Now Playing menu bar window.
@MainActor
public final class ShowNowPlayingMenuBar: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APPX-06",
    title: "Open the Now Playing menu bar window",
    blurb: "Drops down Control Centre's Now Playing item, for skipping a track without "
      + "leaving what you are doing.",
    category: .appIntegrations,
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try MenuBarExtras.press(.nowPlaying)
  }
}
