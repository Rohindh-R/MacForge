import AppKit
import Foundation

/// Shared logic for the bulk-quit actions.
///
/// Quits are requested, not forced: `terminate()` lets an app run its normal shutdown,
/// so a document with unsaved changes still prompts instead of losing work.
@MainActor
enum AppQuitter {
  /// Apps that should never be swept up in a bulk quit.
  ///
  /// Finder ignores a quit request anyway, and quitting ourselves mid-sweep would stop
  /// the remaining apps from being asked.
  private static let protected: Set<String> = [
    "com.apple.finder",
    Bundle.main.bundleIdentifier ?? "com.rohindh.MacForge"
  ]

  static func quitAll(exceptFrontmost: Bool) {
    let frontmost = NSWorkspace.shared.frontmostApplication

    for app in NSWorkspace.shared.runningApplications {
      // Agents and daemons have no UI to quit and are not what the user means.
      guard app.activationPolicy == .regular else { continue }
      guard let identifier = app.bundleIdentifier else { continue }
      guard !protected.contains(identifier) else { continue }
      if exceptFrontmost, app == frontmost {
        continue
      }

      app.terminate()
    }
  }
}

/// `APP-08` — Quit every running app.
@MainActor
public final class QuitAllApps: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APP-08",
    title: "Quit all apps",
    blurb: "Asks every open app to quit. Unsaved work still prompts you.",
    category: .apps,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    AppQuitter.quitAll(exceptFrontmost: false)
  }
}

/// `APP-09` — Quit every running app but the one in front.
@MainActor
public final class QuitAllAppsExceptFrontmost: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APP-09",
    title: "Quit all apps except the frontmost",
    blurb: "Clears everything but what you are working in right now.",
    category: .apps
  )

  public init() {}

  public func perform() async throws {
    AppQuitter.quitAll(exceptFrontmost: true)
  }
}
