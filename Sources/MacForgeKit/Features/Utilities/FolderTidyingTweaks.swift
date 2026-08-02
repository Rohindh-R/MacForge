import Foundation

/// Shared scheduling for the tweaks that tidy a folder in the background.
///
/// Each runs a sweep shortly after activation and then hourly. Hourly is deliberate:
/// these move files, and a tighter loop buys nothing while raising the cost of a bug.
@MainActor
public class FolderTidyingTweak {
  static let ageOption = "age"

  private var timer: Timer?

  public required init() {}

  /// The folder to tidy. Subclasses override.
  public var folder: URL? {
    nil
  }

  /// How old a file must be, in days.
  public var ageInDays: Int {
    30
  }

  /// One pass over the folder. Subclasses override.
  public func sweep(now: Date = Date()) {}

  public func startSweeping() {
    guard timer == nil else { return }

    let timer = Timer(timeInterval: 3600, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.sweep() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer

    sweep()
  }

  public func stopSweeping() {
    timer?.invalidate()
    timer = nil
  }
}

/// `UTIL-10` — Move old downloads into a dated archive folder.
@MainActor
public final class ArchiveOldDownloads: FolderTidyingTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-10",
    title: "Archive old downloads",
    blurb: "Moves downloads you have not touched in a while into a dated Archive folder.",
    category: .utilities,
    options: [
      FeatureOption(
        id: ageOption,
        title: "Archive after",
        kind: .duration(default: 30, choices: [7, 14, 30, 90, 180])
      )
    ]
  )

  override public var folder: URL? {
    FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
  }

  override public var ageInDays: Int {
    options.integer(Self.ageOption, default: 30)
  }

  public func activate() throws {
    startSweeping()
  }

  public func deactivate() {
    stopSweeping()
  }

  override public func sweep(now: Date = Date()) {
    guard let folder else { return }
    Self.archive(in: folder, olderThan: ageInDays, now: now)
  }

  /// Moves everything old enough into the archive.
  ///
  /// - Returns: How many files moved. Exposed so a sweep can be checked against a
  ///   temporary folder rather than the user's real Downloads.
  @discardableResult
  static func archive(in folder: URL, olderThan days: Int, now: Date) -> Int {
    let stale = FolderHousekeeping.itemsToArchive(in: folder, olderThan: days, now: now)
    var moved = 0

    for url in stale {
      let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate ?? now
      let destination = FolderHousekeeping.archiveDestination(
        for: url, in: folder, date: modified
      )
      // One unmovable file must not stop the rest of the sweep.
      if (try? FolderHousekeeping.move(url, to: destination)) != nil {
        moved += 1
      }
    }
    return moved
  }
}

/// `SHOT-05` — Move old screenshots into a dated archive folder.
///
/// Screenshots are saved to the desktop by default, where they accumulate fastest.
@MainActor
public final class ArchiveOldScreenshots: FolderTidyingTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "SHOT-05",
    title: "Archive old screenshots",
    blurb: "Moves screenshots you have not touched in a while into a dated Archive folder.",
    category: .screenshots,
    options: [
      FeatureOption(
        id: ageOption,
        title: "Archive after",
        kind: .duration(default: 14, choices: [7, 14, 30, 90])
      )
    ]
  )

  /// Where macOS is currently saving screenshots, falling back to the desktop.
  override public var folder: URL? {
    if case let .string(path) = SystemDefaults.rawValue("location", in: .screenCapture) {
      return URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
    }
    return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
  }

  override public var ageInDays: Int {
    options.integer(Self.ageOption, default: 14)
  }

  public func activate() throws {
    startSweeping()
  }

  public func deactivate() {
    stopSweeping()
  }

  override public func sweep(now: Date = Date()) {
    guard let folder else { return }
    Self.archiveScreenshots(in: folder, olderThan: ageInDays, now: now)
  }

  /// Archives only files that look like screenshots.
  ///
  /// The desktop holds plenty the user put there on purpose, so unlike Downloads this
  /// sweep matches on name rather than taking everything.
  @discardableResult
  static func archiveScreenshots(in folder: URL, olderThan days: Int, now: Date) -> Int {
    let stale = FolderHousekeeping.itemsToArchive(in: folder, olderThan: days, now: now)
    var moved = 0

    for url in stale where isScreenshot(url) {
      let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
        .contentModificationDate ?? now
      let destination = FolderHousekeeping.archiveDestination(
        for: url, in: folder, date: modified
      )
      if (try? FolderHousekeeping.move(url, to: destination)) != nil {
        moved += 1
      }
    }
    return moved
  }

  /// Whether a file looks like a macOS screenshot.
  ///
  /// Matches the default naming, which is localised, so the check is on the shape —
  /// an image whose name carries a date stamp — rather than the English prefix alone.
  static func isScreenshot(_ url: URL) -> Bool {
    let imageExtensions: Set = ["png", "jpg", "jpeg", "heic", "pdf", "tiff"]
    guard imageExtensions.contains(url.pathExtension.lowercased()) else { return false }

    let name = url.deletingPathExtension().lastPathComponent
    // macOS stamps screenshots with "at" plus a time, and always a yyyy-MM-dd date.
    return name.range(of: #"\d{4}-\d{2}-\d{2}"#, options: .regularExpression) != nil
  }
}

/// `UTIL-11` — Lowercase file extensions in the Downloads folder.
@MainActor
public final class LowercaseDownloadExtensions: FolderTidyingTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-11",
    title: "Lowercase download extensions",
    blurb: "Renames JPG to jpg, PDF to pdf, and so on, as downloads arrive.",
    category: .utilities
  )

  override public var folder: URL? {
    FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
  }

  public func activate() throws {
    startSweeping()
  }

  public func deactivate() {
    stopSweeping()
  }

  override public func sweep(now: Date = Date()) {
    guard let folder else { return }
    Self.lowercaseExtensions(in: folder)
  }

  /// Renames anything with an uppercase extension.
  ///
  /// - Returns: How many files were renamed.
  @discardableResult
  static func lowercaseExtensions(in folder: URL, fileManager: FileManager = .default) -> Int {
    let contents = try? fileManager.contentsOfDirectory(
      at: folder,
      includingPropertiesForKeys: [.isSymbolicLinkKey],
      options: [.skipsHiddenFiles]
    )
    guard let contents else { return 0 }

    var renamed = 0
    for url in contents {
      guard (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink != true
      else { continue }
      guard let name = FolderHousekeeping.lowercasedExtensionName(for: url) else { continue }

      let destination = FolderHousekeeping.nonCollidingDestination(
        url.deletingLastPathComponent().appendingPathComponent(name),
        excluding: url,
        fileManager: fileManager
      )
      if (try? fileManager.moveItem(at: url, to: destination)) != nil {
        renamed += 1
      }
    }
    return renamed
  }
}
