import Foundation

/// `TOG-01` — Toggle dark mode.
///
/// macOS exposes no public API to set the system appearance, so this drives System
/// Events over Apple Events. That needs Automation permission, which macOS prompts for
/// on first use.
@MainActor
public final class ToggleDarkMode: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-01",
    title: "Toggle dark mode",
    blurb: "Switch between light and dark appearance.",
    category: .systemToggles,
    tags: [.highlight],
    permissions: [.automation]
  )

  private static let source = """
  tell application "System Events"
    tell appearance preferences
      set dark mode to not dark mode
    end tell
  end tell
  """

  public init() {}

  public func perform() async throws {
    try AppleScriptRunner.run(Self.source)
  }
}
