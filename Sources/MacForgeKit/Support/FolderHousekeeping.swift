import Foundation

/// File-moving rules shared by the folder-tidying tweaks.
///
/// Every operation here moves files; none deletes. A tidy-up that loses a download is
/// far worse than one that leaves clutter, so the rules are deliberately timid: symlinks
/// and aliases are skipped, existing files are never overwritten, and anything already
/// inside the archive is left alone.
public enum FolderHousekeeping {
  /// Name of the subfolder archived items are moved into.
  public static let archiveFolderName = "Archive"

  /// Whether a path exists and is a directory.
  ///
  /// Lives here rather than on an action because it touches no actor state and is
  /// needed from nonisolated contexts such as the git repository walk.
  public static func isDirectory(_ url: URL, fileManager: FileManager = .default) -> Bool {
    var isDirectory: ObjCBool = false
    let exists = fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory)
    return exists && isDirectory.boolValue
  }

  /// Files old enough to archive.
  ///
  /// - Parameters:
  ///   - olderThan: Age in days. A file is eligible once it has not been modified for
  ///     at least this long.
  ///   - now: Reference point, injected so the rule can be tested without waiting.
  public static func itemsToArchive(
    in folder: URL,
    olderThan days: Int,
    now: Date,
    fileManager: FileManager = .default
  ) -> [URL] {
    let contents = try? fileManager.contentsOfDirectory(
      at: folder,
      includingPropertiesForKeys: [
        .contentModificationDateKey,
        .isSymbolicLinkKey,
        .isDirectoryKey
      ],
      options: [.skipsHiddenFiles]
    )

    guard let contents else { return [] }

    let cutoff = now.addingTimeInterval(-Double(days) * 86400)

    return contents.filter { url in
      // Never recurse into or move the archive itself.
      guard url.lastPathComponent != archiveFolderName else { return false }

      let values = try? url.resourceValues(
        forKeys: [.contentModificationDateKey, .isSymbolicLinkKey]
      )

      // A symlink's target may be somewhere important; moving the link breaks it.
      guard values?.isSymbolicLink != true else { return false }
      guard let modified = values?.contentModificationDate else { return false }

      return modified < cutoff
    }
  }

  /// Where an archived file belongs: `<folder>/Archive/<yyyy-MM>/<name>`.
  ///
  /// Grouping by month keeps the archive navigable instead of turning it into a second
  /// pile of thousands of files.
  public static func archiveDestination(
    for url: URL,
    in folder: URL,
    date: Date
  ) -> URL {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let parts = calendar.dateComponents([.year, .month], from: date)
    let month = String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)

    return folder
      .appendingPathComponent(archiveFolderName, isDirectory: true)
      .appendingPathComponent(month, isDirectory: true)
      .appendingPathComponent(url.lastPathComponent)
  }

  /// A destination that does not already exist, by appending a counter.
  ///
  /// Overwriting a file during a tidy-up would destroy data the user never asked to
  /// lose, so a collision produces `name 2.ext` rather than replacing anything.
  /// - Parameter excluding: The file being moved. On a case-insensitive volume, which
  ///   is the macOS default, renaming `Photo.JPG` to `Photo.jpg` makes the destination
  ///   appear to already exist — it is the same file. Without this, a case-only rename
  ///   would produce `Photo 2.jpg` instead of doing nothing visible.
  public static func nonCollidingDestination(
    _ destination: URL,
    excluding source: URL? = nil,
    fileManager: FileManager = .default
  ) -> URL {
    guard fileManager.fileExists(atPath: destination.path) else { return destination }

    if let source, isSameFile(source, destination, fileManager: fileManager) {
      return destination
    }

    let folder = destination.deletingLastPathComponent()
    let base = destination.deletingPathExtension().lastPathComponent
    let ext = destination.pathExtension

    for counter in 2 ... 999 {
      let name = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
      let candidate = folder.appendingPathComponent(name)
      if !fileManager.fileExists(atPath: candidate.path) {
        return candidate
      }
    }

    // Vanishingly unlikely; leaving the file where it is beats overwriting.
    return destination
  }

  /// Whether two URLs name the same file on disk.
  ///
  /// Compares the filesystem's own identity rather than the paths, so a case-only
  /// difference on a case-insensitive volume is recognised as the same file.
  static func isSameFile(
    _ lhs: URL,
    _ rhs: URL,
    fileManager: FileManager = .default
  ) -> Bool {
    guard fileManager.fileExists(atPath: lhs.path),
          fileManager.fileExists(atPath: rhs.path)
    else {
      return false
    }

    let key: Set<URLResourceKey> = [.fileResourceIdentifierKey]
    guard
      let left = (try? lhs.resourceValues(forKeys: key))?.fileResourceIdentifier,
      let right = (try? rhs.resourceValues(forKeys: key))?.fileResourceIdentifier
    else {
      return false
    }
    return left.isEqual(right)
  }

  /// The same filename with a lowercase extension, or `nil` if it already is one.
  ///
  /// Returns `nil` for extensionless files and for names that are entirely an
  /// extension, such as `.gitignore`, which has no stem to keep.
  public static func lowercasedExtensionName(for url: URL) -> String? {
    let ext = url.pathExtension
    guard !ext.isEmpty, ext != ext.lowercased() else { return nil }

    let stem = url.deletingPathExtension().lastPathComponent
    guard !stem.isEmpty else { return nil }

    return "\(stem).\(ext.lowercased())"
  }

  /// Moves a file, creating intermediate folders and avoiding collisions.
  ///
  /// - Returns: Where the file ended up.
  @discardableResult
  public static func move(
    _ source: URL,
    to destination: URL,
    fileManager: FileManager = .default
  ) throws -> URL {
    try fileManager.createDirectory(
      at: destination.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let target = nonCollidingDestination(
      destination,
      excluding: source,
      fileManager: fileManager
    )

    do {
      try fileManager.moveItem(at: source, to: target)
    } catch {
      throw FeatureError.failed(
        reason: "Could not move \(source.lastPathComponent): \(error.localizedDescription)"
      )
    }
    return target
  }
}
