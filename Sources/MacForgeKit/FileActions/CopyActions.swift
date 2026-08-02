import AppKit
import CryptoKit
import Foundation

/// How multiple selected files are joined when an action produces one line each.
enum SelectionJoining {
  static func join(_ lines: [String]) -> String {
    lines.joined(separator: "\n")
  }
}

/// `CTX-07` / `SVC-01` — Copy the full path of each selected file.
@MainActor
public final class CopyPathAction: FileAction {
  public static let id: FileActionID = "copy-path"
  public static let title = "Copy Path"
  public static let featureIDs: [FeatureID] = ["CTX-07", "SVC-01"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .clipboard(SelectionJoining.join(urls.map(\.path)))
  }
}

/// `CTX-08` — Copy the name of each selected file.
@MainActor
public final class CopyFilenameAction: FileAction {
  public static let id: FileActionID = "copy-filename"
  public static let title = "Copy Filename"
  public static let featureIDs: [FeatureID] = ["CTX-08"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .clipboard(SelectionJoining.join(urls.map(\.lastPathComponent)))
  }
}

/// `CTX-09` — Copy a `file://` URL for each selected file.
@MainActor
public final class CopyFileURLAction: FileAction {
  public static let id: FileActionID = "copy-file-url"
  public static let title = "Copy File URL"
  public static let featureIDs: [FeatureID] = ["CTX-09"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .clipboard(SelectionJoining.join(urls.map(\.absoluteString)))
  }
}

/// `CTX-10` / `SVC-02` — Copy a Markdown link to each selected file.
@MainActor
public final class CopyMarkdownLinkAction: FileAction {
  public static let id: FileActionID = "copy-markdown-link"
  public static let title = "Copy Markdown Link"
  public static let featureIDs: [FeatureID] = ["CTX-10", "SVC-02"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .clipboard(SelectionJoining.join(urls.map { Self.markdownLink(for: $0) }))
  }

  /// A Markdown link whose label is the filename.
  ///
  /// Square brackets in a filename would end the label early, so they are escaped.
  static func markdownLink(for url: URL) -> String {
    let label = url.deletingPathExtension().lastPathComponent
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "[", with: "\\[")
      .replacingOccurrences(of: "]", with: "\\]")
    return "[\(label)](\(url.absoluteString))"
  }
}

/// `CTX-11` / `SVC-03` — Copy the contents of each selected text file.
@MainActor
public final class CopyContentsAction: FileAction {
  public static let id: FileActionID = "copy-contents"
  public static let title = "Copy Contents"
  public static let featureIDs: [FeatureID] = ["CTX-11", "SVC-03"]

  /// Refuse anything large enough to stall the clipboard.
  static let sizeLimit = 10 * 1024 * 1024

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var parts: [String] = []

    for url in urls {
      let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
      guard size <= Self.sizeLimit else {
        throw FeatureError.failed(
          reason: "\(url.lastPathComponent) is too large to copy (over 10 MB)."
        )
      }

      guard let data = try? Data(contentsOf: url),
            let text = String(bytes: data, encoding: .utf8)
      else {
        throw FeatureError.failed(reason: "\(url.lastPathComponent) is not readable text.")
      }
      parts.append(text)
    }

    return .clipboard(SelectionJoining.join(parts))
  }
}

/// The digests offered by ``CopyChecksumAction``.
public enum ChecksumAlgorithm: String, CaseIterable, Sendable {
  case sha256
  case sha512
  case sha1
  case md5

  public var title: String {
    switch self {
    case .sha256: "SHA-256"
    case .sha512: "SHA-512"
    case .sha1: "SHA-1"
    case .md5: "MD5"
    }
  }

  /// Hex digest of a file, read incrementally so a large file is not held in memory.
  func digest(of url: URL) throws -> String {
    let handle: FileHandle
    do {
      handle = try FileHandle(forReadingFrom: url)
    } catch {
      throw FeatureError.failed(
        reason: "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
      )
    }
    defer { try? handle.close() }

    switch self {
    case .sha256: return Self.hex(Self.stream(SHA256(), handle))
    case .sha512: return Self.hex(Self.stream(SHA512(), handle))
    case .sha1: return Self.hex(Self.stream(Insecure.SHA1(), handle))
    case .md5: return Self.hex(Self.stream(Insecure.MD5(), handle))
    }
  }

  private static func stream<H: HashFunction>(_ hasher: H, _ handle: FileHandle) -> H.Digest {
    var hasher = hasher
    while let chunk = try? handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
      hasher.update(data: chunk)
    }
    return hasher.finalize()
  }

  private static func hex(_ digest: some Digest) -> String {
    digest.map { String(format: "%02x", $0) }.joined()
  }
}

/// `CTX-33` / `SVC-04` — Copy a checksum of each selected file.
@MainActor
public final class CopyChecksumAction: FileAction {
  public static let id: FileActionID = "copy-checksum"
  public static let title = "Copy Checksum"
  public static let featureIDs: [FeatureID] = ["CTX-33", "SVC-04"]

  /// Which digest to produce. Surfaces that offer a submenu set this per invocation.
  public var algorithm: ChecksumAlgorithm = .sha256

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let lines = try urls.map { url in
      let digest = try algorithm.digest(of: url)
      // One file gets a bare digest so it can be pasted straight into a comparison;
      // several get the filename too, or the output is unreadable.
      return urls.count == 1 ? digest : "\(digest)  \(url.lastPathComponent)"
    }
    return .clipboard(SelectionJoining.join(lines))
  }
}
