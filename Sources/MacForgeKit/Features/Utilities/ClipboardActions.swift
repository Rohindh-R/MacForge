import AppKit
import Foundation

/// `UTIL-07` — Clear the clipboard.
///
/// Any running app can read the clipboard silently, so clearing it after copying a
/// password or token removes that exposure.
@MainActor
public final class ClearClipboard: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-07",
    title: "Clear the clipboard",
    blurb: "Empties the clipboard so nothing sensitive is left sitting in it.",
    category: .utilities,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    NSPasteboard.general.clearContents()
  }
}
