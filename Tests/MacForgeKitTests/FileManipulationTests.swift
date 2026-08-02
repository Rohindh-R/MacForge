import Foundation
import Testing
@testable import MacForgeKit

/// Covers the actions that change files on disk.
///
/// These move, rename, and delete, so the destructive edges get more attention than the
/// happy paths: a mistake here loses the user's data.
@MainActor
struct FileManipulationTests {
  private func makeFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-manip-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  @discardableResult
  private func makeFile(_ name: String, in folder: URL, contents: String = "x") throws -> URL {
    let url = folder.appendingPathComponent(name)
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    try Data(contents.utf8).write(to: url)
    return url
  }

  private func names(in folder: URL) -> Set<String> {
    Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
  }

  // MARK: - Flatten

  @Test func flattenMovesContentsUpAndRemovesTheFolder() throws {
    let root = try makeFolder()
    let inner = root.appendingPathComponent("inner")
    try makeFile("inner/one.txt", in: root)
    try makeFile("inner/two.txt", in: root)

    try FlattenFolderAction.flatten(inner)

    #expect(names(in: root) == ["one.txt", "two.txt"])
    #expect(!FileManager.default.fileExists(atPath: inner.path))
  }

  @Test func flattenRenamesRatherThanOverwrites() throws {
    let root = try makeFolder()
    try makeFile("clash.txt", in: root, contents: "outer")
    let inner = root.appendingPathComponent("inner")
    try makeFile("inner/clash.txt", in: root, contents: "inner")

    try FlattenFolderAction.flatten(inner)

    // The outer file must survive untouched; the inner one lands beside it.
    #expect(names(in: root) == ["clash.txt", "clash 2.txt"])
    let outer = try String(contentsOf: root.appendingPathComponent("clash.txt"), encoding: .utf8)
    #expect(outer == "outer")
  }

  @Test func flattenRemovesAnAlreadyEmptyFolder() throws {
    let root = try makeFolder()
    let inner = root.appendingPathComponent("inner")
    try FileManager.default.createDirectory(at: inner, withIntermediateDirectories: true)

    try FlattenFolderAction.flatten(inner)

    #expect(!FileManager.default.fileExists(atPath: inner.path))
  }

  @Test func flattenKeepsAFolderItCouldNotEmpty() throws {
    let root = try makeFolder()
    let inner = root.appendingPathComponent("inner")
    try makeFile("inner/precious.txt", in: root, contents: "irreplaceable")

    // A read-only parent refuses new entries, so the move out of `inner` fails —
    // while `inner` itself stays perfectly deletable. That is the combination that
    // makes the empty-check load-bearing: without it, the folder and the file inside
    // it would be deleted after failing to move.
    try FileManager.default.setAttributes(
      [.posixPermissions: NSNumber(value: 0o500)],
      ofItemAtPath: root.path
    )
    defer {
      try? FileManager.default.setAttributes(
        [.posixPermissions: NSNumber(value: 0o755)],
        ofItemAtPath: root.path
      )
    }

    #expect(throws: FeatureError.self) {
      try FlattenFolderAction.flatten(inner)
    }

    #expect(FileManager.default.fileExists(atPath: inner.path))
    let survivor = inner.appendingPathComponent("precious.txt")
    #expect(FileManager.default.fileExists(atPath: survivor.path))
  }

  @Test func flattenMovesWhatItCanEvenWhenOneItemFails() throws {
    let root = try makeFolder()
    let inner = root.appendingPathComponent("inner")
    try makeFile("inner/movable.txt", in: root)
    let stuck = try makeFile("inner/stuck.txt", in: root)
    try ToggleLockAction.setLocked(true, on: stuck)
    defer { try? ToggleLockAction.setLocked(false, on: stuck) }

    #expect(throws: FeatureError.self) {
      try FlattenFolderAction.flatten(inner)
    }

    // Aborting on the first error would leave the rest stranded with no indication
    // of how far it got.
    #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("movable.txt").path))
  }

  // MARK: - Executable bit

  @Test func makeExecutableAddsExecuteWhereReadIsAllowed() throws {
    let folder = try makeFolder()
    let script = try makeFile("run.sh", in: folder)
    try FileManager.default.setAttributes(
      [.posixPermissions: NSNumber(value: 0o644)],
      ofItemAtPath: script.path
    )

    try MakeExecutableAction.makeExecutable(script)

    let mode = try #require(
      (FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? NSNumber)?
        .uint16Value
    )
    #expect(mode == 0o755)
  }

  @Test func makeExecutableKeepsAPrivateFilePrivate() throws {
    let folder = try makeFolder()
    let script = try makeFile("secret.sh", in: folder)
    try FileManager.default.setAttributes(
      [.posixPermissions: NSNumber(value: 0o600)],
      ofItemAtPath: script.path
    )

    try MakeExecutableAction.makeExecutable(script)

    let mode = try #require(
      (FileManager.default.attributesOfItem(atPath: script.path)[.posixPermissions] as? NSNumber)?
        .uint16Value
    )
    // Forcing 0o755 would make a private script world-readable.
    #expect(mode == 0o700)
  }

  // MARK: - Lock

  @Test func lockAndUnlockRoundTrip() throws {
    let folder = try makeFolder()
    let file = try makeFile("locked.txt", in: folder)

    #expect(!ToggleLockAction.isLocked(file))

    try ToggleLockAction.setLocked(true, on: file)
    #expect(ToggleLockAction.isLocked(file))

    try ToggleLockAction.setLocked(false, on: file)
    #expect(!ToggleLockAction.isLocked(file))
  }

  // MARK: - Symlinks

  @Test func resolvesAnAbsoluteLink() throws {
    let folder = try makeFolder()
    let target = try makeFile("target.txt", in: folder)
    let link = folder.appendingPathComponent("link.txt")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)

    #expect(ShowSymlinkOriginalAction.target(of: link)?.lastPathComponent == "target.txt")
  }

  @Test func resolvesARelativeLinkAgainstItsOwnFolder() throws {
    let folder = try makeFolder()
    try makeFile("target.txt", in: folder)
    let link = folder.appendingPathComponent("link.txt")
    try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "target.txt")

    // A relative destination is relative to the link's folder, not the working
    // directory of whatever process resolves it.
    #expect(ShowSymlinkOriginalAction.target(of: link)?.lastPathComponent == "target.txt")
  }

  @Test func reportsNothingForABrokenLink() throws {
    let folder = try makeFolder()
    let link = folder.appendingPathComponent("dangling.txt")
    try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "gone.txt")

    #expect(ShowSymlinkOriginalAction.target(of: link) == nil)
  }

  // MARK: - Comparison

  @Test func identicalFilesAreRecognised() throws {
    let folder = try makeFolder()
    let one = try makeFile("a.txt", in: folder, contents: "same")
    let two = try makeFile("b.txt", in: folder, contents: "same")

    #expect(try IsIdenticalAction.areIdentical(one, two))
  }

  @Test func differentContentsOfTheSameLengthAreNotIdentical() throws {
    let folder = try makeFolder()
    let one = try makeFile("a.txt", in: folder, contents: "abcd")
    let two = try makeFile("b.txt", in: folder, contents: "abce")

    // Equal sizes are the case where a size-only check would be wrong.
    #expect(try !IsIdenticalAction.areIdentical(one, two))
  }

  @Test func comparisonNeedsExactlyTwoFiles() throws {
    let folder = try makeFolder()
    let one = try makeFile("a.txt", in: folder)

    #expect(!IsIdenticalAction().accepts([one]))
    #expect(!IsIdenticalAction().accepts([one, one, one]))
    #expect(IsIdenticalAction().accepts([one, one]))
  }

  // MARK: - Folder tree

  @Test func treeListsContentsInOrderAndMarksFolders() throws {
    let root = try makeFolder()
    try makeFile("b.txt", in: root)
    try makeFile("a.txt", in: root)
    try makeFile("sub/c.txt", in: root)

    let tree = CopyFolderTreeAction.tree(for: root)
    let lines = tree.split(separator: "\n").map(String.init)

    #expect(lines[0] == root.lastPathComponent)
    #expect(lines.contains { $0.hasSuffix("a.txt") })
    #expect(lines.contains { $0.hasSuffix("sub/") })
    // Natural ordering, so a.txt precedes b.txt.
    let indexA = try #require(lines.firstIndex { $0.hasSuffix("a.txt") })
    let indexB = try #require(lines.firstIndex { $0.hasSuffix("b.txt") })
    #expect(indexA < indexB)
  }

  @Test func treeStopsAtTheDepthLimit() throws {
    let root = try makeFolder()
    var deep = root
    for level in 0 ..< 10 {
      deep = deep.appendingPathComponent("level\(level)")
    }
    try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
    try Data("x".utf8).write(to: deep.appendingPathComponent("buried.txt"))

    let tree = CopyFolderTreeAction.tree(for: root)

    // Walking an arbitrarily deep tree would look like a hang and paste unreadably.
    #expect(!tree.contains("buried.txt"))
    #expect(tree.contains("level0/"))
  }

  // MARK: - Git

  @Test func findsTheRepositoryRoot() throws {
    let root = try makeFolder()
    try FileManager.default.createDirectory(
      at: root.appendingPathComponent(".git"),
      withIntermediateDirectories: true
    )
    let nested = try makeFile("src/deep/file.swift", in: root)

    #expect(GitRepository.root(for: nested)?.standardizedFileURL == root.standardizedFileURL)
  }

  @Test func reportsNoRootOutsideARepository() throws {
    let folder = try makeFolder()
    let file = try makeFile("loose.txt", in: folder)

    #expect(GitRepository.root(for: file) == nil)
  }

  @Test func treatsAGitFileAsARootForWorktrees() throws {
    let root = try makeFolder()
    // A worktree or submodule has a .git *file*, not a directory.
    try Data("gitdir: /elsewhere".utf8).write(to: root.appendingPathComponent(".git"))
    let nested = try makeFile("a/b.txt", in: root)

    #expect(GitRepository.root(for: nested)?.standardizedFileURL == root.standardizedFileURL)
  }

  @Test(arguments: [
    ("git@github.com:owner/repo.git", "https://github.com/owner/repo"),
    ("https://github.com/owner/repo.git", "https://github.com/owner/repo"),
    ("https://gitlab.com/group/sub/repo", "https://gitlab.com/group/sub/repo"),
    ("git@bitbucket.org:team/proj.git", "https://bitbucket.org/team/proj")
  ])
  func convertsRemotesToBrowsableURLs(remote: String, expected: String) {
    #expect(GitRepository.browseURL(fromRemote: remote)?.absoluteString == expected)
  }

  @Test(arguments: ["", "   ", "not a url", "ssh://"])
  func refusesRemotesItCannotConvert(remote: String) {
    // Guessing a web URL for an unrecognised remote would open the wrong page.
    #expect(GitRepository.browseURL(fromRemote: remote) == nil)
  }
}
