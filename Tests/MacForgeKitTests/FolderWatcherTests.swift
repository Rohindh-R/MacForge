import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct FolderWatcherTests {
  @Test(arguments: [
    "report.download", "movie.crdownload", "archive.part", "data.partial", "scratch.tmp"
  ])
  func partialDownloadsAreNotComplete(name: String) {
    // Browsers write to a placeholder and rename on completion; acting on the
    // placeholder opens a half-written file.
    #expect(!FolderWatcher.isComplete(URL(fileURLWithPath: "/tmp/\(name)")))
  }

  @Test(arguments: ["invite.ics", "photo.png", "README", "notes.txt"])
  func finishedFilesAreComplete(name: String) {
    #expect(FolderWatcher.isComplete(URL(fileURLWithPath: "/tmp/\(name)")))
  }

  @Test func partialDetectionIgnoresCase() {
    #expect(!FolderWatcher.isComplete(URL(fileURLWithPath: "/tmp/movie.CRDOWNLOAD")))
  }

  // MARK: - Calendar invitations

  @Test func recognisesFinishedInvitations() {
    #expect(AutoOpenCalendarInvites.isInvitation(URL(fileURLWithPath: "/tmp/meeting.ics")))
    #expect(AutoOpenCalendarInvites.isInvitation(URL(fileURLWithPath: "/tmp/meeting.ICS")))
  }

  @Test func ignoresOtherDownloads() {
    #expect(!AutoOpenCalendarInvites.isInvitation(URL(fileURLWithPath: "/tmp/photo.png")))
    // A half-downloaded invitation would open as a broken event.
    #expect(!AutoOpenCalendarInvites.isInvitation(
      URL(fileURLWithPath: "/tmp/meeting.ics.download")
    ))
  }

  // MARK: - Choosing which screenshot to copy

  @Test func picksTheNewestOfABurst() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-shots-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    let now = Date()
    var urls: [URL] = []
    for (index, offset) in [-30.0, -10.0, -20.0].enumerated() {
      let url = folder.appendingPathComponent("Screenshot 2026-03-1\(index) at 10.00.00.png")
      try Data("x".utf8).write(to: url)
      try FileManager.default.setAttributes(
        [.modificationDate: now.addingTimeInterval(offset)],
        ofItemAtPath: url.path
      )
      urls.append(url)
    }

    // A burst of captures should leave the last one on the clipboard, not whichever
    // the directory listing happened to return first.
    let newest = CopyScreenshotsToClipboard.newestScreenshot(among: urls)
    #expect(newest?.lastPathComponent == "Screenshot 2026-03-11 at 10.00.00.png")
  }

  @Test func ignoresNonScreenshots() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-shots-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    let photo = folder.appendingPathComponent("holiday.png")
    try Data("x".utf8).write(to: photo)

    #expect(CopyScreenshotsToClipboard.newestScreenshot(among: [photo]) == nil)
  }

  @Test func returnsNothingForAnEmptyBatch() {
    #expect(CopyScreenshotsToClipboard.newestScreenshot(among: []) == nil)
  }
}
