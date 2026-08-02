import Foundation
import Testing
@testable import MacForgeKit

/// Covers moving and copying selections, which relocate the user's files.
@MainActor
struct TransferActionTests {
  private func makeFolder(_ name: String = "") throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-transfer-\(name)\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  @discardableResult
  private func makeFile(_ name: String, in folder: URL, contents: String = "x") throws -> URL {
    let url = folder.appendingPathComponent(name)
    try Data(contents.utf8).write(to: url)
    return url
  }

  private func names(in folder: URL) -> Set<String> {
    Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
  }

  @Test func moveRelocatesFiles() throws {
    let source = try makeFolder("src")
    let target = try makeFolder("dst")
    let file = try makeFile("a.txt", in: source)

    try TransferDestinations.transfer([file], to: target, move: true)

    #expect(names(in: target) == ["a.txt"])
    #expect(names(in: source).isEmpty)
  }

  @Test func copyLeavesTheOriginal() throws {
    let source = try makeFolder("src")
    let target = try makeFolder("dst")
    let file = try makeFile("a.txt", in: source)

    try TransferDestinations.transfer([file], to: target, move: false)

    #expect(names(in: target) == ["a.txt"])
    #expect(names(in: source) == ["a.txt"])
  }

  @Test func collisionsAreRenamedNotOverwritten() throws {
    let source = try makeFolder("src")
    let target = try makeFolder("dst")
    try makeFile("a.txt", in: target, contents: "existing")
    let file = try makeFile("a.txt", in: source, contents: "incoming")

    try TransferDestinations.transfer([file], to: target, move: true)

    #expect(names(in: target) == ["a.txt", "a 2.txt"])
    let kept = try String(contentsOf: target.appendingPathComponent("a.txt"), encoding: .utf8)
    #expect(kept == "existing")
  }

  @Test func refusesToMoveAFolderIntoItself() throws {
    let folder = try makeFolder("self")
    let inner = folder.appendingPathComponent("inner")
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)

    // Moving a folder inside itself would destroy it.
    #expect(throws: FeatureError.self) {
      try TransferDestinations.transfer([folder], to: inner, move: true)
    }
    #expect(FileManager.default.fileExists(atPath: folder.path))
  }

  @Test func refusesToMoveAFolderOntoItself() throws {
    let folder = try makeFolder("same")

    #expect(throws: FeatureError.self) {
      try TransferDestinations.transfer([folder], to: folder, move: true)
    }
    #expect(FileManager.default.fileExists(atPath: folder.path))
  }

  @Test func reportsWhatFailedAndKeepsWhatWorked() throws {
    let source = try makeFolder("src")
    let target = try makeFolder("dst")
    let good = try makeFile("good.txt", in: source)

    // The source folder itself cannot go inside the target and also be its own parent,
    // so pairing a valid file with an invalid folder exercises the partial path.
    #expect(throws: FeatureError.self) {
      try TransferDestinations.transfer([good, target], to: target, move: true)
    }

    // The valid item still moved; a half-undone transfer is worse than a reported
    // partial one.
    #expect(names(in: target).contains("good.txt"))
  }

  // MARK: - Recent destinations

  @Test func recentsRememberTheMostRecentFirst() throws {
    let first = try makeFolder("one")
    let second = try makeFolder("two")

    TransferDestinations.remember(first)
    TransferDestinations.remember(second)

    #expect(TransferDestinations.recents.first?.path == second.path)
  }

  @Test func recentsDoNotRepeatAFolder() throws {
    let folder = try makeFolder("repeat")

    TransferDestinations.remember(folder)
    TransferDestinations.remember(folder)

    #expect(TransferDestinations.recents.filter { $0.path == folder.path }.count == 1)
  }

  @Test func recentsDropFoldersThatNoLongerExist() throws {
    let folder = try makeFolder("gone")
    TransferDestinations.remember(folder)
    try FileManager.default.removeItem(at: folder)

    // Offering a destination that has been deleted would fail on click.
    #expect(!TransferDestinations.recents.contains { $0.path == folder.path })
  }

  // MARK: - Combining folders

  @Test func combiningNeedsMoreThanOneFolder() throws {
    let one = try makeFolder("a")

    #expect(!CombineFoldersAction().accepts([one]))
    #expect(CombineFoldersAction().accepts([one, one]))
  }

  @Test func combiningRejectsFiles() throws {
    let folder = try makeFolder("a")
    let file = try makeFile("a.txt", in: folder)

    #expect(!CombineFoldersAction().accepts([folder, file]))
  }
}
