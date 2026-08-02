import AppKit
import Foundation

/// `UTIL-27` — Bring Terminal forward, or hide it if it is already frontmost.
///
/// Acts as a visor: one shortcut both shows and dismisses the terminal.
@MainActor
public final class ToggleTerminal: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-27",
    title: "Toggle Terminal",
    blurb: "Brings Terminal to the front, or hides it if it is already there.",
    category: .utilities,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    try await AppVisor.toggle(
      bundleIdentifier: "com.apple.Terminal",
      displayName: "Terminal"
    )
  }
}
