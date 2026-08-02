import Darwin
import Foundation
import Testing
@testable import MacForgeKit

/// Exercises the file-moving rules against throwaway folders.
///
/// These tweaks move the user's real files, so the rules get more coverage than most:
/// a mistake here loses data rather than just misbehaving.
@MainActor
struct FolderHousekeepingTests {
  private func makeFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  @discardableResult
  private func makeFile(
    _ name: String,
    in folder: URL,
    modified: Date = Date()
  ) throws -> URL {
    let url = folder.appendingPathComponent(name)
    try Data("x".utf8).write(to: url)
    try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: url.path)
    return url
  }

  /// Sets a symlink's own modification time.
  ///
  /// `FileManager.setAttributes` follows the link and stamps the target instead, which
  /// silently made the symlink test vacuous: the link stayed too new to be a candidate,
  /// so it passed whether or not symlinks were skipped.
  private func setSymlinkModified(_ url: URL, to date: Date) {
    let seconds = Int(date.timeIntervalSince1970)
    var times = [
      timeval(tv_sec: seconds, tv_usec: 0),
      timeval(tv_sec: seconds, tv_usec: 0)
    ]
    _ = lutimes(url.path, &times)
  }

  private func names(in folder: URL) -> Set<String> {
    let contents = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return Set(contents)
  }

  // MARK: - Selecting what to archive

  @Test func selectsOnlyFilesOlderThanTheCutoff() throws {
    let folder = try makeFolder()
    let now = Date()
    try makeFile("old.txt", in: folder, modified: now.addingTimeInterval(-40 * 86400))
    try makeFile("recent.txt", in: folder, modified: now.addingTimeInterval(-2 * 86400))

    let stale = FolderHousekeeping.itemsToArchive(in: folder, olderThan: 30, now: now)

    #expect(stale.map(\.lastPathComponent) == ["old.txt"])
  }

  @Test func neverArchivesTheArchiveItself() throws {
    let folder = try makeFolder()
    let now = Date()
    let archive = folder.appendingPathComponent(FolderHousekeeping.archiveFolderName)
    try FileManager.default.createDirectory(at: archive, withIntermediateDirectories: true)
    try FileManager.default.setAttributes(
      [.modificationDate: now.addingTimeInterval(-400 * 86400)],
      ofItemAtPath: archive.path
    )

    let stale = FolderHousekeeping.itemsToArchive(in: folder, olderThan: 30, now: now)

    // Archiving the archive would nest it inside itself on every sweep.
    #expect(stale.isEmpty)
  }

  @Test func skipsSymlinks() throws {
    let folder = try makeFolder()
    let now = Date()
    let target = try makeFile("target.txt", in: folder, modified: now)
    let link = folder.appendingPathComponent("link.txt")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
    setSymlinkModified(link, to: now.addingTimeInterval(-400 * 86400))

    // The link really is old enough to be picked up, so exclusion has to come from the
    // symlink check rather than from the age filter.
    let age = try #require(
      (try? link.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    )
    #expect(age < now.addingTimeInterval(-100 * 86400), "test setup failed to age the link")

    let stale = FolderHousekeeping.itemsToArchive(in: folder, olderThan: 30, now: now)

    // Moving a symlink breaks whatever points through it.
    #expect(!stale.map(\.lastPathComponent).contains("link.txt"))
  }

  @Test func aMissingFolderYieldsNothingRatherThanFailing() {
    let missing = FileManager.default.temporaryDirectory
      .appendingPathComponent("does-not-exist-\(UUID().uuidString)")

    #expect(FolderHousekeeping.itemsToArchive(in: missing, olderThan: 30, now: Date()).isEmpty)
  }

  // MARK: - Destinations

  @Test func archiveDestinationIsGroupedByMonth() throws {
    let folder = URL(fileURLWithPath: "/tmp/downloads")
    var components = DateComponents()
    components.year = 2026
    components.month = 3
    components.day = 15
    let date = try #require(Calendar(identifier: .gregorian).date(from: components))

    let destination = FolderHousekeeping.archiveDestination(
      for: URL(fileURLWithPath: "/tmp/downloads/report.pdf"),
      in: folder,
      date: date
    )

    #expect(destination.path == "/tmp/downloads/Archive/2026-03/report.pdf")
  }

  @Test func aFreeDestinationIsReturnedUnchanged() throws {
    let folder = try makeFolder()

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("new.pdf")
    )

    // Without this, dropping the exists-check entirely would go unnoticed: every
    // other case here expects a counter.
    #expect(destination.lastPathComponent == "new.pdf")
  }

  @Test func collisionsGetACounterInsteadOfOverwriting() throws {
    let folder = try makeFolder()
    try makeFile("report.pdf", in: folder)

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("report.pdf")
    )

    // Overwriting during a tidy-up would destroy a file the user never asked to lose.
    #expect(destination.lastPathComponent == "report 2.pdf")
  }

  @Test func collisionCounterKeepsClimbing() throws {
    let folder = try makeFolder()
    try makeFile("report.pdf", in: folder)
    try makeFile("report 2.pdf", in: folder)

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("report.pdf")
    )

    #expect(destination.lastPathComponent == "report 3.pdf")
  }

  @Test func aCaseOnlyRenameIsNotACollision() throws {
    let folder = try makeFolder()
    let source = try makeFile("Photo.JPG", in: folder)

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("Photo.jpg"),
      excluding: source
    )

    // macOS volumes are case-insensitive by default, so the destination "already
    // exists" — as the very file being renamed. Appending a counter here would turn
    // Photo.JPG into "Photo 2.jpg".
    #expect(destination.lastPathComponent == "Photo.jpg")
  }

  @Test func aRealCollisionStillGetsACounterEvenWithAnExclusion() throws {
    let folder = try makeFolder()
    let source = try makeFile("a.pdf", in: folder)
    try makeFile("b.pdf", in: folder)

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("b.pdf"),
      excluding: source
    )

    #expect(destination.lastPathComponent == "b 2.pdf")
  }

  @Test func extensionlessCollisionsStillGetACounter() throws {
    let folder = try makeFolder()
    try makeFile("README", in: folder)

    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("README")
    )

    #expect(destination.lastPathComponent == "README 2")
  }

  // MARK: - Moving

  @Test func movingCreatesIntermediateFolders() throws {
    let folder = try makeFolder()
    let file = try makeFile("old.txt", in: folder)
    let destination = folder
      .appendingPathComponent("Archive/2026-03/old.txt")

    let landed = try FolderHousekeeping.move(file, to: destination)

    #expect(FileManager.default.fileExists(atPath: landed.path))
    #expect(!FileManager.default.fileExists(atPath: file.path))
  }

  // MARK: - Lowercasing extensions

  @Test func lowercasesOnlyWhenItWouldChangeSomething() {
    #expect(FolderHousekeeping.lowercasedExtensionName(
      for: URL(fileURLWithPath: "/tmp/Photo.JPG")
    ) == "Photo.jpg")

    #expect(FolderHousekeeping.lowercasedExtensionName(
      for: URL(fileURLWithPath: "/tmp/photo.jpg")
    ) == nil)
  }

  @Test func leavesExtensionlessAndDotfilesAlone() {
    #expect(FolderHousekeeping.lowercasedExtensionName(
      for: URL(fileURLWithPath: "/tmp/README")
    ) == nil)

    // ".GITIGNORE" is all extension and no stem; renaming it would produce a bare dot.
    #expect(FolderHousekeeping.lowercasedExtensionName(
      for: URL(fileURLWithPath: "/tmp/.GITIGNORE")
    ) == nil)
  }

  @Test func preservesTheStemsCase() {
    #expect(FolderHousekeeping.lowercasedExtensionName(
      for: URL(fileURLWithPath: "/tmp/MyReport.PDF")
    ) == "MyReport.pdf")
  }

  // MARK: - End to end

  @Test func archivingASweepMovesOnlyStaleFiles() throws {
    let folder = try makeFolder()
    let now = Date()
    try makeFile("old.txt", in: folder, modified: now.addingTimeInterval(-40 * 86400))
    try makeFile("fresh.txt", in: folder, modified: now)

    let moved = ArchiveOldDownloads.archive(in: folder, olderThan: 30, now: now)

    #expect(moved == 1)
    #expect(names(in: folder).contains("fresh.txt"))
    #expect(!names(in: folder).contains("old.txt"))
  }

  @Test func lowercasingASweepRenamesInPlace() throws {
    let folder = try makeFolder()
    try makeFile("Photo.JPG", in: folder)
    try makeFile("keep.txt", in: folder)

    let renamed = LowercaseDownloadExtensions.lowercaseExtensions(in: folder)

    #expect(renamed == 1)
    #expect(names(in: folder) == ["Photo.jpg", "keep.txt"])
  }

  @Test func screenshotSweepIgnoresOrdinaryFiles() throws {
    let folder = try makeFolder()
    let now = Date()
    let old = now.addingTimeInterval(-40 * 86400)
    try makeFile("Screenshot 2026-03-15 at 10.02.11.png", in: folder, modified: old)
    try makeFile("holiday.png", in: folder, modified: old)
    try makeFile("notes.txt", in: folder, modified: old)

    let moved = ArchiveOldScreenshots.archiveScreenshots(in: folder, olderThan: 30, now: now)

    // The desktop holds plenty the user put there on purpose.
    #expect(moved == 1)
    #expect(names(in: folder).contains("holiday.png"))
    #expect(names(in: folder).contains("notes.txt"))
  }

  @Test func screenshotDetectionNeedsBothAnImageAndADate() {
    #expect(ArchiveOldScreenshots.isScreenshot(
      URL(fileURLWithPath: "/tmp/Screenshot 2026-03-15 at 10.02.11.png")
    ))
    // Localised names differ, so the check is on shape, not the English prefix.
    #expect(ArchiveOldScreenshots.isScreenshot(
      URL(fileURLWithPath: "/tmp/Bildschirmfoto 2026-03-15 um 10.02.11.png")
    ))
    #expect(!ArchiveOldScreenshots.isScreenshot(URL(fileURLWithPath: "/tmp/holiday.png")))
    #expect(!ArchiveOldScreenshots.isScreenshot(
      URL(fileURLWithPath: "/tmp/notes 2026-03-15.txt")
    ))
  }
}
