import AppKit
import Foundation

/// `UTIL-22` — Open calendar invitations as they finish downloading.
///
/// A downloaded `.ics` normally sits in Downloads until it is found by hand, by which
/// time the invitation is often stale.
@MainActor
public final class AutoOpenCalendarInvites: Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-22",
    title: "Open downloaded calendar invitations",
    blurb: "Opens .ics files in Calendar as soon as they finish downloading.",
    category: .utilities
  )

  private var watcher: FolderWatcher?

  public init() {}

  public func activate() throws {
    guard watcher == nil else {
      return
    }
    guard let downloads = FileManager.default
      .urls(for: .downloadsDirectory, in: .userDomainMask).first
    else {
      throw FeatureError.unsupported(reason: "there is no Downloads folder")
    }

    let watcher = FolderWatcher(folder: downloads) { urls in
      for url in urls where Self.isInvitation(url) {
        NSWorkspace.shared.open(url)
      }
    }
    try watcher.start()
    self.watcher = watcher
  }

  public func deactivate() {
    watcher?.stop()
    watcher = nil
  }

  static func isInvitation(_ url: URL) -> Bool {
    FolderWatcher.isComplete(url) && url.pathExtension.lowercased() == "ics"
  }
}

/// `SHOT-04` — Copy each new screenshot to the clipboard.
///
/// Keeps the file on disk as well, so the screenshot can be pasted immediately without
/// giving up the saved copy.
@MainActor
public final class CopyScreenshotsToClipboard: Tweak {
  public static let metadata = FeatureMetadata(
    id: "SHOT-04",
    title: "Copy screenshots to the clipboard",
    blurb: "Puts each new screenshot on the clipboard as well as saving it.",
    category: .screenshots,
    tags: [.highlight]
  )

  private var watcher: FolderWatcher?

  public init() {}

  /// Where macOS is currently saving screenshots, falling back to the desktop.
  static var screenshotFolder: URL? {
    if case let .string(path) = SystemDefaults.rawValue("location", in: .screenCapture) {
      return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }
    return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
  }

  public func activate() throws {
    guard watcher == nil else {
      return
    }
    guard let folder = Self.screenshotFolder else {
      throw FeatureError.unsupported(reason: "the screenshot folder could not be found")
    }

    let watcher = FolderWatcher(folder: folder) { urls in
      // Only the newest one: a burst of captures should leave the last on the
      // clipboard, not whichever the directory listing happened to return first.
      guard let newest = Self.newestScreenshot(among: urls) else {
        return
      }
      Self.copyToClipboard(newest)
    }
    try watcher.start()
    self.watcher = watcher
  }

  public func deactivate() {
    watcher?.stop()
    watcher = nil
  }

  static func newestScreenshot(among urls: [URL]) -> URL? {
    urls
      .filter { FolderWatcher.isComplete($0) && ArchiveOldScreenshots.isScreenshot($0) }
      .max { lhs, rhs in
        let left = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?
          .contentModificationDate ?? .distantPast
        let right = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?
          .contentModificationDate ?? .distantPast
        return left < right
      }
  }

  @discardableResult
  static func copyToClipboard(_ url: URL) -> Bool {
    guard let image = NSImage(contentsOf: url) else {
      return false
    }
    NSPasteboard.general.clearContents()
    return NSPasteboard.general.writeObjects([image])
  }
}
