import AppKit
import Foundation

/// Show-or-hide behaviour for an app bound to a single shortcut.
///
/// Pressing the shortcut brings the app forward; pressing it again while the app is
/// frontmost hides it. Launching it if it is not running makes the first press work
/// from a cold start.
@MainActor
enum AppVisor {
  static func toggle(bundleIdentifier: String, displayName: String) async throws {
    let running = NSWorkspace.shared.runningApplications
      .first { $0.bundleIdentifier == bundleIdentifier }

    guard let running else {
      try await launch(bundleIdentifier: bundleIdentifier, displayName: displayName)
      return
    }

    // Frontmost means the shortcut was pressed to dismiss it.
    if running.isActive {
      running.hide()
      return
    }

    running.unhide()
    running.activate()
  }

  private static func launch(bundleIdentifier: String, displayName: String) async throws {
    guard let url = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: bundleIdentifier
    ) else {
      throw FeatureError.unsupported(reason: "\(displayName) is not installed")
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
  }
}

/// `FIND-15` — Bring Finder forward, or hide it if it is already frontmost.
@MainActor
public final class ToggleFinder: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "FIND-15",
    title: "Toggle Finder",
    blurb: "Brings Finder to the front, or hides it if it is already there.",
    category: .finder,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    try await AppVisor.toggle(bundleIdentifier: "com.apple.finder", displayName: "Finder")
  }
}
