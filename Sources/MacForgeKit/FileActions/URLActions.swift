import AppKit
import Foundation

/// Finds links inside files.
public enum LinkExtraction {
  /// Every http and https URL in a piece of text, in order, without duplicates.
  ///
  /// Order is preserved rather than sorted: the first link in a document is usually
  /// the one the reader wants.
  public static func urls(in text: String) -> [URL] {
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    else {
      return []
    }

    let range = NSRange(text.startIndex ..< text.endIndex, in: text)
    var seen = Set<String>()
    var found: [URL] = []

    detector.enumerateMatches(in: text, range: range) { match, _, _ in
      guard let url = match?.url else { return }
      let scheme = url.scheme?.lowercased()
      // Only web links: a detector match on a bare "www.x" or a mailto is rarely what
      // "open the URLs in this file" means.
      guard scheme == "http" || scheme == "https" else { return }
      guard seen.insert(url.absoluteString).inserted else { return }
      found.append(url)
    }
    return found
  }

  /// Reads a file as text, if it is text at all.
  public static func text(of url: URL, limit: Int = 5 * 1024 * 1024) -> String? {
    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    guard size <= limit, let data = try? Data(contentsOf: url) else {
      return nil
    }
    return String(bytes: data, encoding: .utf8)
  }
}

/// `SVC-09` — Copy every link found in the selection.
@MainActor
public final class CopyURLsAction: FileAction {
  public static let id: FileActionID = "copy-urls"
  public static let title = "Copy URLs"
  public static let featureIDs: [FeatureID] = ["SVC-09"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let links = urls
      .compactMap { LinkExtraction.text(of: $0) }
      .flatMap { LinkExtraction.urls(in: $0) }

    guard !links.isEmpty else {
      throw FeatureError.failed(reason: "No links were found in the selection.")
    }
    return .clipboard(links.map(\.absoluteString).joined(separator: "\n"))
  }
}

/// `SVC-09` — Open every link found in the selection.
@MainActor
public final class OpenURLsAction: FileAction {
  public static let id: FileActionID = "open-urls"
  public static let title = "Open URLs"

  /// Shares `SVC-09` with ``CopyURLsAction``: the checklist entry is "Open URLs /
  /// Copy URLs", one entry that needs both halves to be satisfied.
  public static let featureIDs: [FeatureID] = ["SVC-09"]

  /// Above this many, opening them all would flood the browser.
  static let confirmationThreshold = 10

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let links = urls
      .compactMap { LinkExtraction.text(of: $0) }
      .flatMap { LinkExtraction.urls(in: $0) }

    guard !links.isEmpty else {
      throw FeatureError.failed(reason: "No links were found in the selection.")
    }

    guard links.count <= Self.confirmationThreshold || Self.confirm(count: links.count) else {
      return .silent
    }

    for link in links {
      NSWorkspace.shared.open(link)
    }
    return .silent
  }

  private static func confirm(count: Int) -> Bool {
    let alert = NSAlert()
    alert.messageText = "Open \(count) links?"
    alert.informativeText = "They will all open in your browser."
    alert.addButton(withTitle: "Open")
    alert.addButton(withTitle: "Cancel")
    return alert.runModal() == .alertFirstButtonReturn
  }
}

/// `CTX-47` / `SVC-23` — Compare a file against one picked in a panel.
///
/// The non-interactive version needs two files selected in Finder; this one starts from
/// a single selection and asks for the other, which is the more common case when
/// checking a download against an original.
@MainActor
public final class IsIdenticalInteractiveAction: FileAction {
  public static let id: FileActionID = "is-identical-interactive"
  public static let title = "Is Identical To…"
  public static let featureIDs: [FeatureID] = ["CTX-47", "SVC-23"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && !FolderHousekeeping.isDirectory(urls[0])
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let panel = NSOpenPanel()
    panel.title = "Compare With"
    panel.prompt = "Compare"
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let other = panel.url else {
      return .silent
    }

    let identical = try IsIdenticalAction.areIdentical(urls[0], other)
    return .message(
      identical
        ? "\(urls[0].lastPathComponent) and \(other.lastPathComponent) are identical."
        : "\(urls[0].lastPathComponent) and \(other.lastPathComponent) differ."
    )
  }
}

/// `CTX-14` — Cut files here, to be moved by a later paste.
///
/// The context menu counterpart of the ⌘X remap, for people who would rather click.
@MainActor
public final class CutFilesAction: FileAction {
  public static let id: FileActionID = "cut-files"
  public static let title = "Cut"
  public static let featureIDs: [FeatureID] = ["CTX-14"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    FinderCutClipboard.markForMove(urls)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects(urls as [NSURL])
    return .message("\(urls.count) item(s) ready to move. Use Paste Here to finish.")
  }
}

/// `CTX-17` — Complete a cut started with ``CutFilesAction``.
@MainActor
public final class PasteMoveHereAction: FileAction {
  public static let id: FileActionID = "paste-move-here"
  public static let title = "Move Here"

  /// Shares `CTX-17` with ``PasteHereAction``: the checklist entry is "Copy Here /
  /// Move Here", one entry covering both directions.
  public static let featureIDs: [FeatureID] = ["CTX-17"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0]) && FinderCutClipboard.hasPendingMove
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let files = FinderCutClipboard.pending
    guard !files.isEmpty else {
      throw FeatureError.failed(reason: "Nothing has been cut.")
    }
    FinderCutClipboard.clear()
    try TransferDestinations.transfer(files, to: urls[0], move: true)
    return .message("Moved \(files.count) item(s) here.")
  }
}
