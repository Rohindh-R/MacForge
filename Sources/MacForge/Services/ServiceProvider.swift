import AppKit
import Foundation
import MacForgeKit

/// Exposes file actions through the system-wide Services menu.
///
/// Each entry is declared in the app's `NSServices` Info.plist array and routed here by
/// name. The work itself lives in ``FileActionCatalog``, shared with every other
/// surface, so this file only translates between the pasteboard and a URL list.
@MainActor
final class ServiceProvider: NSObject {
  /// Wires the provider into the responder chain.
  ///
  /// Registering also refreshes the Services cache, so entries appear without a logout
  /// the first time the app runs.
  static func install() {
    NSApp.servicesProvider = ServiceProvider()
    NSUpdateDynamicServices()
  }

  // MARK: - Service entry points

  @objc func copyPath(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-path", pasteboard, error)
  }

  @objc func copyFilename(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-filename", pasteboard, error)
  }

  @objc func copyFileURL(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-file-url", pasteboard, error)
  }

  @objc func copyMarkdownLink(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-markdown-link", pasteboard, error)
  }

  @objc func copyContents(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-contents", pasteboard, error)
  }

  @objc func copyChecksum(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-checksum", pasteboard, error)
  }

  @objc func showFileSize(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("file-size", pasteboard, error)
  }

  @objc func showDimensions(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("media-dimensions", pasteboard, error)
  }

  @objc func showDates(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("file-dates", pasteboard, error)
  }

  @objc func showAppInfo(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("app-info", pasteboard, error)
  }

  @objc func makeSymlink(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("make-symlink", pasteboard, error)
  }

  @objc func showSymlinkOriginal(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("show-symlink-original", pasteboard, error)
  }

  @objc func newFolderInside(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("new-folder-inside", pasteboard, error)
  }

  @objc func flattenFolder(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("flatten-folder", pasteboard, error)
  }

  @objc func makeExecutable(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("make-executable", pasteboard, error)
  }

  @objc func unquarantine(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("unquarantine", pasteboard, error)
  }

  @objc func toggleLock(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("toggle-lock", pasteboard, error)
  }

  @objc func isIdentical(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("is-identical", pasteboard, error)
  }

  @objc func copyFolderTree(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-folder-tree", pasteboard, error)
  }

  @objc func openInTerminal(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("open-in-terminal", pasteboard, error)
  }

  @objc func newTextFile(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("new-text-file", pasteboard, error)
  }

  @objc func updateModifiedDate(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("update-modified-date", pasteboard, error)
  }

  @objc func airDrop(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("airdrop", pasteboard, error)
  }

  @objc func email(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("email", pasteboard, error)
  }

  @objc func runShortcut(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("run-shortcut", pasteboard, error)
  }

  @objc func moveTo(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("move-to", pasteboard, error)
  }

  @objc func combineFolders(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("combine-folders", pasteboard, error)
  }

  @objc func folderColor(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("folder-color", pasteboard, error)
  }

  @objc func toggleHiddenFiles(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("toggle-hidden-files", pasteboard, error)
  }

  @objc func invertSelection(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("invert-selection", pasteboard, error)
  }

  @objc func copyTo(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-to", pasteboard, error)
  }

  @objc func shareItems(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("share", pasteboard, error)
  }

  @objc func scanCode(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("scan-code", pasteboard, error)
  }

  @objc func copyURLs(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("copy-urls", pasteboard, error)
  }

  @objc func openURLs(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("open-urls", pasteboard, error)
  }

  @objc func isIdenticalInteractive(
    _ pasteboard: NSPasteboard,
    userData: String?,
    error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    handle("is-identical-interactive", pasteboard, error)
  }

  // MARK: - Plumbing

  private func handle(
    _ id: FileActionID,
    _ pasteboard: NSPasteboard,
    _ error: AutoreleasingUnsafeMutablePointer<NSString>
  ) {
    let urls = Self.fileURLs(from: pasteboard)

    guard !urls.isEmpty else {
      error.pointee = "Select one or more files first." as NSString
      return
    }

    // The service call must return promptly, so the work runs detached and reports
    // through an alert rather than the error pointer, which is only read on return.
    Task { @MainActor in
      do {
        let message = try await FileActionCatalog.run(id: id, on: urls)
        if let message, Self.presentsMessage(id) {
          Self.showMessage(message, title: Self.title(for: id))
        }
      } catch {
        Self.showMessage(error.localizedDescription, title: "MacForge")
      }
    }
  }

  /// Actions whose result is informational rather than a clipboard write.
  private static func presentsMessage(_ id: FileActionID) -> Bool {
    [
      "file-size", "media-dimensions", "file-dates", "app-info",
      "unquarantine", "toggle-lock", "is-identical", "move-to",
      "combine-folders", "remove-location-metadata", "remove-all-metadata",
      "delete-immediately", "toggle-hidden-files", "copy-to",
      "is-identical-interactive", "cut-files", "paste-move-here"
    ].contains(id.rawValue)
  }

  private static func title(for id: FileActionID) -> String {
    FileActionCatalog.shared.action(id: id).map { type(of: $0).title } ?? "MacForge"
  }

  static func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    return pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
  }

  private static func showMessage(_ text: String, title: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = text
    alert.runModal()
  }
}
