import AppKit
import Foundation

/// `CTX-46` / `SVC-22` — Say whether the selected files have identical contents.
@MainActor
public final class IsIdenticalAction: FileAction {
  public static let id: FileActionID = "is-identical"
  public static let title = "Is Identical"
  public static let featureIDs: [FeatureID] = ["CTX-46", "SVC-22"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 2 && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let identical = try Self.areIdentical(urls[0], urls[1])
    return .message(identical ? "The two files are identical." : "The two files differ.")
  }

  /// Compares two files by content.
  ///
  /// Sizes are checked first: files of different lengths cannot match, and that avoids
  /// hashing two large files to learn something already known.
  static func areIdentical(_ lhs: URL, _ rhs: URL) throws -> Bool {
    let leftSize = (try? lhs.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
    let rightSize = (try? rhs.resourceValues(forKeys: [.fileSizeKey]))?.fileSize

    guard let leftSize, let rightSize else {
      throw FeatureError.failed(reason: "Could not read both files.")
    }
    guard leftSize == rightSize else {
      return false
    }

    return try ChecksumAlgorithm.sha256.digest(of: lhs)
      == ChecksumAlgorithm.sha256.digest(of: rhs)
  }
}

/// `CTX-48` / `SVC-24` — Copy an indented listing of a folder's contents.
@MainActor
public final class CopyFolderTreeAction: FileAction {
  public static let id: FileActionID = "copy-folder-tree"
  public static let title = "Copy Folder Tree"
  public static let featureIDs: [FeatureID] = ["CTX-48", "SVC-24"]

  /// Depth beyond which the listing stops.
  ///
  /// A deep tree pasted into a message is unreadable, and walking an entire home
  /// folder would take long enough to look like a hang.
  static let maximumDepth = 5

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0])
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .clipboard(Self.tree(for: urls[0]))
  }

  static func tree(
    for folder: URL,
    depth: Int = 0,
    fileManager: FileManager = .default
  ) -> String {
    var lines: [String] = depth == 0 ? [folder.lastPathComponent] : []

    guard depth < maximumDepth else {
      return lines.joined(separator: "\n")
    }

    let contents = (try? fileManager.contentsOfDirectory(
      at: folder,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    ))?.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
      == .orderedAscending
    } ?? []

    let indent = String(repeating: "  ", count: depth + 1)

    for item in contents {
      let isDirectory = (try? item.resourceValues(forKeys: [.isDirectoryKey]))?
        .isDirectory ?? false
      lines.append("\(indent)\(item.lastPathComponent)\(isDirectory ? "/" : "")")

      guard isDirectory else { continue }
      let nested = tree(for: item, depth: depth + 1, fileManager: fileManager)
      if !nested.isEmpty {
        lines.append(nested)
      }
    }

    return lines.joined(separator: "\n")
  }
}

/// `CTX-21` / `SVC-11` — Open a Terminal window at the selection.
@MainActor
public final class OpenInTerminalAction: FileAction {
  public static let id: FileActionID = "open-in-terminal"
  public static let title = "Open in Terminal"
  public static let featureIDs: [FeatureID] = ["CTX-21", "SVC-11"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    // A selected file means the user wants its folder, not to open the file itself.
    let folder = FolderHousekeeping.isDirectory(urls[0])
      ? urls[0]
      : urls[0].deletingLastPathComponent()

    guard let terminal = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Terminal"
    ) else {
      throw FeatureError.unsupported(reason: "Terminal is not installed")
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    try await NSWorkspace.shared.open(
      [folder],
      withApplicationAt: terminal,
      configuration: configuration
    )
    return .silent
  }
}

/// `CTX-03` — Open the selected folder in a new Finder window.
@MainActor
public final class OpenInNewWindowAction: FileAction {
  public static let id: FileActionID = "open-in-new-window"
  public static let title = "Open in New Window"
  public static let featureIDs: [FeatureID] = ["CTX-03"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    for url in urls {
      NSWorkspace.shared.open(url)
    }
    return .silent
  }
}

/// `CTX-35` / `SVC-07` — Read a QR code or barcode out of an image file.
@MainActor
public final class ScanCodeInFileAction: FileAction {
  public static let id: FileActionID = "scan-code"
  public static let title = "Scan QR Code"
  public static let featureIDs: [FeatureID] = ["CTX-35", "SVC-07"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { MediaDimensionsAction.isMedia($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var payloads: [String] = []

    for url in urls {
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
      else {
        continue
      }
      try payloads.append(contentsOf: ScreenCapture.detectBarcodes(in: image))
    }

    guard !payloads.isEmpty else {
      throw FeatureError.failed(reason: "No code was found in the selection.")
    }
    return .clipboard(payloads.joined(separator: "\n"))
  }
}
