import AppKit
import FinderSync
import Foundation
import MacForgeKit

/// Adds MacForge's actions to Finder's right-click menu.
///
/// The extension only builds the menu and forwards the choice. macOS forces a Finder
/// Sync extension to be sandboxed even though the host app is not, so it cannot
/// reliably read arbitrary selected files; the host does the work and holds the one
/// implementation of every action.
///
/// Not available in iCloud, Dropbox, or OneDrive folders — macOS blocks third-party
/// Finder Sync extensions where a sync client already claims the directory. That is a
/// platform limit, not something to work around.
///
/// `FIFinderSync`'s callbacks are declared nonisolated but are delivered on the main
/// thread, which is why the bodies assert main-actor isolation rather than hopping.
final class FinderSyncExtension: FIFinderSync {
  override init() {
    super.init()

    // Monitoring the volume roots is what makes the menu appear anywhere the user
    // works, rather than only inside one folder.
    let volumes = FileManager.default.mountedVolumeURLs(
      includingResourceValuesForKeys: nil,
      options: [.skipHiddenVolumes]
    ) ?? [URL(fileURLWithPath: "/")]

    FIFinderSyncController.default().directoryURLs = Set(volumes)
  }

  override func menu(for menuKind: FIMenuKind) -> NSMenu? {
    // `NSMenu` is not Sendable, so it cannot be returned out of `assumeIsolated`
    // directly. Writing it to a local is safe here: this callback is delivered on the
    // main thread, which is the isolation being asserted, so nothing crosses threads.
    nonisolated(unsafe) var built: NSMenu?
    MainActor.assumeIsolated { built = Self.buildMenu() }
    return built
  }

  @MainActor
  private static func buildMenu() -> NSMenu? {
    let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
    guard !urls.isEmpty else {
      return nil
    }

    let applicable = FileActionCatalog.shared.actions(for: urls)
    guard !applicable.isEmpty else {
      return nil
    }

    let menu = NSMenu(title: "MacForge")
    let root = NSMenuItem(title: "MacForge", action: nil, keyEquivalent: "")
    let submenu = NSMenu(title: "MacForge")

    for action in applicable {
      submenu.addItem(entry(for: action))
    }

    root.submenu = submenu
    menu.addItem(root)
    return menu
  }

  @MainActor
  private static func entry(for action: any FileAction) -> NSMenuItem {
    let title = type(of: action).title
    let identifier = type(of: action).id.rawValue

    // Checksums offer a digest each rather than one entry that guesses which is wanted.
    guard identifier == CopyChecksumAction.id.rawValue else {
      let item = NSMenuItem(
        title: title,
        action: #selector(FinderSyncExtension.runAction(_:)),
        keyEquivalent: ""
      )
      item.representedObject = [identifier]
      return item
    }

    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    let algorithms = NSMenu(title: title)
    for algorithm in ChecksumAlgorithm.allCases {
      let entry = NSMenuItem(
        title: algorithm.title,
        action: #selector(FinderSyncExtension.runAction(_:)),
        keyEquivalent: ""
      )
      entry.representedObject = [identifier, algorithm.rawValue]
      algorithms.addItem(entry)
    }
    item.submenu = algorithms
    return item
  }

  @objc private func runAction(_ sender: NSMenuItem) {
    // Read what is needed off the menu item before crossing into the isolated closure;
    // `NSMenuItem` itself is not Sendable, but the strings are.
    let parts = sender.representedObject as? [String] ?? []

    MainActor.assumeIsolated {
      guard let id = parts.first else {
        return
      }
      let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
      guard !urls.isEmpty else {
        return
      }

      let request = FileActionRequest(
        actionID: FileActionID(rawValue: id),
        urls: urls,
        variant: parts.count > 1 ? parts[1] : nil
      )

      guard let url = request.url() else {
        return
      }
      NSWorkspace.shared.open(url)
    }
  }
}
