import AppKit
import Foundation

/// Shared repository lookup for the git actions.
public enum GitRepository {
  /// The working-tree root containing a path, or `nil` if it is not in a repository.
  ///
  /// Walks upward looking for `.git`, which is a directory in a normal clone and a file
  /// in a worktree or submodule — both count.
  public static func root(for url: URL, fileManager: FileManager = .default) -> URL? {
    var current = FolderHousekeeping.isDirectory(url) ? url : url.deletingLastPathComponent()
    current = current.standardizedFileURL

    while current.path != "/" {
      if fileManager.fileExists(atPath: current.appendingPathComponent(".git").path) {
        return current
      }
      let parent = current.deletingLastPathComponent()
      // Guard against a path that cannot climb any further, which would spin forever.
      guard parent.path != current.path else {
        return nil
      }
      current = parent
    }
    return nil
  }

  /// Converts a git remote to a browsable https URL.
  ///
  /// Handles the `git@host:owner/repo.git` form as well as https, and strips the
  /// trailing `.git`. Returns `nil` for anything else, since guessing a web URL for an
  /// unknown host would open the wrong page.
  public static func browseURL(fromRemote remote: String) -> URL? {
    var text = remote.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return nil }

    if text.hasSuffix(".git") {
      text = String(text.dropLast(4))
    }

    if text.hasPrefix("http://") || text.hasPrefix("https://") {
      return URL(string: text)
    }

    // scp-style: [user@]host:path
    guard let atIndex = text.firstIndex(of: "@") else { return nil }
    let afterUser = text[text.index(after: atIndex)...]
    guard let colonIndex = afterUser.firstIndex(of: ":") else { return nil }

    let host = String(afterUser[..<colonIndex])
    let path = String(afterUser[afterUser.index(after: colonIndex)...])
    guard !host.isEmpty, !path.isEmpty else { return nil }

    return URL(string: "https://\(host)/\(path)")
  }
}

/// `CTX-40` — Reveal the repository root in Finder.
@MainActor
public final class GitGoToRootAction: FileAction {
  public static let id: FileActionID = "git-root"
  public static let title = "Git: Go to Root"
  public static let featureIDs: [FeatureID] = ["CTX-40"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && GitRepository.root(for: urls[0]) != nil
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let root = GitRepository.root(for: urls[0]) else {
      throw FeatureError.failed(reason: "That item is not inside a git repository.")
    }
    NSWorkspace.shared.activateFileViewerSelecting([root])
    return .silent
  }
}

/// `CTX-41` — Open the repository's remote in a browser.
@MainActor
public final class GitShowOnRemoteAction: FileAction {
  public static let id: FileActionID = "git-show-remote"
  public static let title = "Git: Show on Remote"
  public static let featureIDs: [FeatureID] = ["CTX-41"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && GitRepository.root(for: urls[0]) != nil
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let root = GitRepository.root(for: urls[0]) else {
      throw FeatureError.failed(reason: "That item is not inside a git repository.")
    }

    let remote = try Shell.run(
      "/usr/bin/git",
      ["-C", root.path, "config", "--get", "remote.origin.url"]
    )

    guard let url = GitRepository.browseURL(fromRemote: remote) else {
      throw FeatureError.failed(reason: "This repository has no browsable remote.")
    }

    NSWorkspace.shared.open(url)
    return .silent
  }
}
