import AppKit
import Foundation

/// Moving and copying a selection to a folder the user picks.
///
/// Recent destinations are remembered so the common case — filing into the same folder
/// repeatedly — does not mean navigating a panel every time.
@MainActor
public enum TransferDestinations {
  private static let storageKey = "fileAction.recentDestinations"
  private static let limit = 8

  public static var recents: [URL] {
    (UserDefaults.standard.stringArray(forKey: storageKey) ?? [])
      .map { URL(fileURLWithPath: $0) }
      .filter { FolderHousekeeping.isDirectory($0) }
  }

  static func remember(_ folder: URL) {
    var paths = recents.map(\.path)
    paths.removeAll { $0 == folder.path }
    paths.insert(folder.path, at: 0)
    UserDefaults.standard.set(Array(paths.prefix(limit)), forKey: storageKey)
  }

  /// Asks for a destination folder.
  static func choose(prompt: String) -> URL? {
    let panel = NSOpenPanel()
    panel.title = prompt
    panel.prompt = prompt
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.canCreateDirectories = true
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let folder = panel.url else {
      return nil
    }
    remember(folder)
    return folder
  }

  /// Moves or copies a selection into a folder.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` naming whatever could not be
  ///   transferred. Items that did transfer are left where they landed rather than
  ///   being rolled back — a half-undone move is worse than a reported partial one.
  static func transfer(
    _ urls: [URL],
    to folder: URL,
    move: Bool,
    fileManager: FileManager = .default
  ) throws {
    var failures: [String] = []

    for url in urls {
      // Moving a folder into itself would destroy it; the filesystem stops this, but
      // failing early gives a clearer message than an errno.
      guard !folder.path.hasPrefix(url.path + "/"), folder.path != url.path else {
        failures.append(url.lastPathComponent)
        continue
      }

      let destination = FolderHousekeeping.nonCollidingDestination(
        folder.appendingPathComponent(url.lastPathComponent),
        excluding: url,
        fileManager: fileManager
      )

      do {
        if move {
          try fileManager.moveItem(at: url, to: destination)
        } else {
          try fileManager.copyItem(at: url, to: destination)
        }
      } catch {
        failures.append(url.lastPathComponent)
      }
    }

    guard failures.isEmpty else {
      throw FeatureError.failed(
        reason: "Could not \(move ? "move" : "copy"): \(failures.joined(separator: ", "))"
      )
    }
  }
}

/// `CTX-15` / `SVC-10` — Move the selection to a chosen folder.
@MainActor
public final class MoveToAction: FileAction {
  public static let id: FileActionID = "move-to"
  public static let title = "Move To…"
  public static let featureIDs: [FeatureID] = ["CTX-15", "SVC-10"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let folder = TransferDestinations.choose(prompt: "Move") else {
      return .silent
    }
    try TransferDestinations.transfer(urls, to: folder, move: true)
    return .message("Moved \(urls.count) item(s) to \(folder.lastPathComponent).")
  }
}

/// `CTX-16` — Copy the selection to a chosen folder.
@MainActor
public final class CopyToAction: FileAction {
  public static let id: FileActionID = "copy-to"
  public static let title = "Copy To…"
  public static let featureIDs: [FeatureID] = ["CTX-16"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let folder = TransferDestinations.choose(prompt: "Copy") else {
      return .silent
    }
    try TransferDestinations.transfer(urls, to: folder, move: false)
    return .message("Copied \(urls.count) item(s) to \(folder.lastPathComponent).")
  }
}

/// `CTX-49` / `SVC-25` — Merge several folders into one.
@MainActor
public final class CombineFoldersAction: FileAction {
  public static let id: FileActionID = "combine-folders"
  public static let title = "Combine Contents of Folders"
  public static let featureIDs: [FeatureID] = ["CTX-49", "SVC-25"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count > 1 && urls.allSatisfy { FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    // The first selected folder receives the rest, which keeps the result somewhere
    // the user already chose rather than inventing a new folder.
    let target = urls[0]
    let sources = Array(urls.dropFirst())

    var moved = 0
    for source in sources {
      let contents = (try? FileManager.default.contentsOfDirectory(
        at: source,
        includingPropertiesForKeys: nil
      )) ?? []

      try TransferDestinations.transfer(contents, to: target, move: true)
      moved += contents.count

      // Only remove a source that actually emptied.
      let remaining = (try? FileManager.default.contentsOfDirectory(atPath: source.path)) ?? []
      if remaining.isEmpty {
        try? FileManager.default.removeItem(at: source)
      }
    }

    return .message("Moved \(moved) item(s) into \(target.lastPathComponent).")
  }
}

/// `CTX-24` / `SVC-06` — Run one of the user's Shortcuts on the selection.
@MainActor
public final class RunShortcutAction: FileAction {
  public static let id: FileActionID = "run-shortcut"
  public static let title = "Run Shortcut…"
  public static let featureIDs: [FeatureID] = ["CTX-24", "SVC-06"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && !ShortcutsCatalog.allShortcuts().isEmpty
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let shortcuts = ShortcutsCatalog.allShortcuts()
    guard let name = Self.chooseShortcut(from: shortcuts) else {
      return .silent
    }
    try ShortcutsCatalog.run(name, input: urls)
    return .silent
  }

  private static func chooseShortcut(from shortcuts: [String]) -> String? {
    let alert = NSAlert()
    alert.messageText = "Run Shortcut"
    alert.informativeText = "Choose a shortcut to run on the selection."

    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 25))
    popup.addItems(withTitles: shortcuts)
    alert.accessoryView = popup
    alert.addButton(withTitle: "Run")
    alert.addButton(withTitle: "Cancel")

    guard alert.runModal() == .alertFirstButtonReturn else {
      return nil
    }
    return popup.titleOfSelectedItem
  }
}
