import AppKit
import Darwin
import Foundation

/// `CTX-13` / `SVC-13` — Make a symbolic link beside each selected item.
@MainActor
public final class MakeSymlinkAction: FileAction {
  public static let id: FileActionID = "make-symlink"
  public static let title = "Make Symlink"
  public static let featureIDs: [FeatureID] = ["CTX-13", "SVC-13"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    for url in urls {
      let destination = FolderHousekeeping.nonCollidingDestination(
        url.deletingLastPathComponent()
          .appendingPathComponent("\(url.lastPathComponent) symlink")
      )
      do {
        try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: url)
      } catch {
        throw FeatureError.failed(
          reason: "Could not link \(url.lastPathComponent): \(error.localizedDescription)"
        )
      }
    }
    return .silent
  }
}

/// `CTX-50` / `SVC-26` — Reveal what a symbolic link points at.
@MainActor
public final class ShowSymlinkOriginalAction: FileAction {
  public static let id: FileActionID = "show-symlink-original"
  public static let title = "Show Symlink Original"
  public static let featureIDs: [FeatureID] = ["CTX-50", "SVC-26"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { url in
      (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
    }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let targets = urls.compactMap { Self.target(of: $0) }
    guard !targets.isEmpty else {
      throw FeatureError.failed(reason: "The link points at something that no longer exists.")
    }
    NSWorkspace.shared.activateFileViewerSelecting(targets)
    return .silent
  }

  /// Where a link points, resolved to an absolute path.
  ///
  /// A link's stored destination may be relative to the link's own folder, so a bare
  /// relative target has to be resolved against that folder rather than the process's
  /// working directory.
  static func target(of link: URL) -> URL? {
    guard let raw = try? FileManager.default.destinationOfSymbolicLink(atPath: link.path) else {
      return nil
    }
    let resolved = raw.hasPrefix("/")
      ? URL(fileURLWithPath: raw)
      : link.deletingLastPathComponent().appendingPathComponent(raw).standardizedFileURL

    return FileManager.default.fileExists(atPath: resolved.path) ? resolved : nil
  }
}

/// `CTX-28` / `SVC-15` — Make a new folder inside the selected folder.
@MainActor
public final class NewFolderInsideAction: FileAction {
  public static let id: FileActionID = "new-folder-inside"
  public static let title = "New Folder Inside"
  public static let featureIDs: [FeatureID] = ["CTX-28", "SVC-15"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0])
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let folder = FolderHousekeeping.nonCollidingDestination(
      urls[0].appendingPathComponent("untitled folder")
    )
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    } catch {
      throw FeatureError.failed(reason: error.localizedDescription)
    }
    NSWorkspace.shared.activateFileViewerSelecting([folder])
    return .silent
  }
}

/// `CTX-29` / `SVC-16` — Move a folder's contents up and remove the folder.
@MainActor
public final class FlattenFolderAction: FileAction {
  public static let id: FileActionID = "flatten-folder"
  public static let title = "Flatten Folder"
  public static let featureIDs: [FeatureID] = ["CTX-29", "SVC-16"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    for folder in urls {
      try Self.flatten(folder)
    }
    return .silent
  }

  /// Moves everything one level up, then removes the folder if it emptied.
  ///
  /// One unmovable item does not abort the rest: the remaining files are still moved,
  /// and the failures are reported at the end. Aborting on the first error would leave
  /// the folder half-flattened with no indication of how far it got.
  ///
  /// The folder is removed only when nothing is left in it. A move that left files
  /// behind must never delete them.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` naming what could not be moved.
  static func flatten(_ folder: URL, fileManager: FileManager = .default) throws {
    let parent = folder.deletingLastPathComponent()
    let contents = (try? fileManager.contentsOfDirectory(
      at: folder,
      includingPropertiesForKeys: nil
    )) ?? []

    var failures: [String] = []

    for item in contents {
      let destination = FolderHousekeeping.nonCollidingDestination(
        parent.appendingPathComponent(item.lastPathComponent),
        fileManager: fileManager
      )
      do {
        try fileManager.moveItem(at: item, to: destination)
      } catch {
        failures.append(item.lastPathComponent)
      }
    }

    let remaining = (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
    if remaining.isEmpty {
      try? fileManager.removeItem(at: folder)
    }

    guard failures.isEmpty else {
      throw FeatureError.failed(
        reason: "Could not move: \(failures.joined(separator: ", ")). The folder was kept."
      )
    }
  }
}

/// `CTX-30` / `SVC-17` — Mark a file as executable.
@MainActor
public final class MakeExecutableAction: FileAction {
  public static let id: FileActionID = "make-executable"
  public static let title = "Make Executable"
  public static let featureIDs: [FeatureID] = ["CTX-30", "SVC-17"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    for url in urls {
      try Self.makeExecutable(url)
    }
    return .silent
  }

  /// Adds the execute bit wherever read is already allowed.
  ///
  /// Copying the read bits rather than forcing 0o755 keeps a private file private: a
  /// 0o600 script becomes 0o700, not world-readable.
  static func makeExecutable(_ url: URL, fileManager: FileManager = .default) throws {
    let attributes = try? fileManager.attributesOfItem(atPath: url.path)
    guard let current = attributes?[.posixPermissions] as? NSNumber else {
      throw FeatureError.failed(reason: "Could not read permissions for \(url.lastPathComponent).")
    }

    var mode = current.uint16Value
    for shift in [0, 3, 6] where mode & (0o4 << UInt16(shift)) != 0 {
      mode |= 0o1 << UInt16(shift)
    }

    do {
      try fileManager.setAttributes(
        [.posixPermissions: NSNumber(value: mode)],
        ofItemAtPath: url.path
      )
    } catch {
      throw FeatureError.failed(reason: error.localizedDescription)
    }
  }
}

/// `CTX-34` / `SVC-14` — Remove the quarantine flag macOS puts on downloads.
@MainActor
public final class UnquarantineAction: FileAction {
  public static let id: FileActionID = "unquarantine"
  public static let title = "Unquarantine"
  public static let featureIDs: [FeatureID] = ["CTX-34", "SVC-14"]

  static let attribute = "com.apple.quarantine"

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.contains { Self.isQuarantined($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var cleared = 0
    for url in urls where Self.isQuarantined(url) {
      // Recursive, because an app bundle carries the flag on files inside it too.
      cleared += Self.removeQuarantine(from: url)
    }
    return .message(cleared == 1 ? "Removed quarantine from 1 item."
      : "Removed quarantine from \(cleared) items.")
  }

  static func isQuarantined(_ url: URL) -> Bool {
    getxattr(url.path, attribute, nil, 0, 0, XATTR_NOFOLLOW) >= 0
  }

  /// Clears the flag on a path and everything beneath it.
  @discardableResult
  static func removeQuarantine(from url: URL) -> Int {
    var cleared = 0

    if isQuarantined(url), removexattr(url.path, attribute, XATTR_NOFOLLOW) == 0 {
      cleared += 1
    }

    guard FolderHousekeeping.isDirectory(url) else {
      return cleared
    }

    let enumerator = FileManager.default.enumerator(atPath: url.path)
    while let relative = enumerator?.nextObject() as? String {
      let child = url.appendingPathComponent(relative)
      if isQuarantined(child), removexattr(child.path, attribute, XATTR_NOFOLLOW) == 0 {
        cleared += 1
      }
    }
    return cleared
  }
}

/// `CTX-39` / `SVC-21` — Lock or unlock the selection.
@MainActor
public final class ToggleLockAction: FileAction {
  public static let id: FileActionID = "toggle-lock"
  public static let title = "Lock / Unlock"
  public static let featureIDs: [FeatureID] = ["CTX-39", "SVC-21"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    // One switch for the whole selection: if anything is unlocked, lock everything.
    // Toggling each item individually would leave a mixed selection still mixed.
    let shouldLock = urls.contains { !Self.isLocked($0) }

    for url in urls {
      try Self.setLocked(shouldLock, on: url)
    }
    return .message(shouldLock ? "Locked \(urls.count) item(s)." :
      "Unlocked \(urls.count) item(s).")
  }

  static func isLocked(_ url: URL, fileManager: FileManager = .default) -> Bool {
    let attributes = try? fileManager.attributesOfItem(atPath: url.path)
    return (attributes?[.immutable] as? NSNumber)?.boolValue ?? false
  }

  static func setLocked(_ locked: Bool, on url: URL, fileManager: FileManager = .default) throws {
    do {
      try fileManager.setAttributes([.immutable: NSNumber(value: locked)], ofItemAtPath: url.path)
    } catch {
      throw FeatureError.failed(
        reason: "Could not change \(url.lastPathComponent): \(error.localizedDescription)"
      )
    }
  }
}
