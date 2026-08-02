import AppKit
import Foundation

/// Shared behaviour for the "copy a link to the selected item" actions.
@MainActor
enum LinkCopying {
  /// Runs a script that returns a URL, and puts it on the clipboard.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` if nothing is selected, which
  ///   AppleScript reports as an empty result rather than an error.
  static func copyLink(from source: String, emptyMessage: String) throws {
    let link = try AppleScriptRunner.string(source)

    guard let link, !link.isEmpty else {
      throw FeatureError.failed(reason: emptyMessage)
    }

    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(link, forType: .string)
  }
}

/// `APPX-01` — Copy a link to the selected message in Mail.
///
/// The `message://` URL reopens the message in Mail, which makes it useful in notes and
/// task lists.
@MainActor
public final class CopyMailMessageLink: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APPX-01",
    title: "Copy link to the selected mail",
    blurb: "Copies a message:// link that reopens the selected message in Mail.",
    category: .appIntegrations,
    permissions: [.automation]
  )

  private static let source = """
  tell application "Mail"
    set chosen to selection
    if (count of chosen) is 0 then return ""
    return "message://%3c" & (message id of item 1 of chosen) & "%3e"
  end tell
  """

  public init() {}

  public func perform() async throws {
    try LinkCopying.copyLink(
      from: Self.source,
      emptyMessage: "Select a message in Mail first."
    )
  }
}

/// `APPX-02` — Copy a link to the selected note in Notes.
@MainActor
public final class CopyNoteLink: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "APPX-02",
    title: "Copy link to the selected note",
    blurb: "Copies a link that reopens the selected note in Notes.",
    category: .appIntegrations,
    permissions: [.automation]
  )

  private static let source = """
  tell application "Notes"
    set chosen to selection
    if (count of chosen) is 0 then return ""
    return "notes://showNote?identifier=" & (id of item 1 of chosen)
  end tell
  """

  public init() {}

  public func perform() async throws {
    try LinkCopying.copyLink(
      from: Self.source,
      emptyMessage: "Select a note in Notes first."
    )
  }
}
