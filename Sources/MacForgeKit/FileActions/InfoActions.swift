import AppKit
import AVFoundation
import Foundation

/// `CTX-05` — Show the total size of the selection.
@MainActor
public final class FileSizeAction: FileAction {
  public static let id: FileActionID = "file-size"
  public static let title = "File Size"
  public static let featureIDs: [FeatureID] = ["CTX-05"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let total = urls.reduce(0) { $0 + Self.size(of: $1) }
    let formatted = ByteCountFormatter.string(fromByteCount: Int64(total), countStyle: .file)

    guard urls.count > 1 else {
      return .message("\(urls[0].lastPathComponent): \(formatted)")
    }
    return .message("\(urls.count) items: \(formatted)")
  }

  /// Size in bytes, recursing into folders.
  ///
  /// Finder's own size for a folder is the sum of its contents, so a folder reporting
  /// its directory-entry size would be useless.
  static func size(of url: URL) -> Int {
    guard FileManager.default.fileExists(atPath: url.path) else {
      return 0
    }

    guard FolderHousekeeping.isDirectory(url) else {
      return (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
    }

    let enumerator = FileManager.default.enumerator(
      at: url,
      includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
    )
    var total = 0
    while let child = enumerator?.nextObject() as? URL {
      let values = try? child.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
      guard values?.isRegularFile == true else { continue }
      total += values?.fileSize ?? 0
    }
    return total
  }
}

/// `CTX-04` — Show the pixel dimensions of an image or video.
@MainActor
public final class MediaDimensionsAction: FileAction {
  public static let id: FileActionID = "media-dimensions"
  public static let title = "Image/Video Dimensions"
  public static let featureIDs: [FeatureID] = ["CTX-04"]

  static let imageExtensions: Set<String> = [
    "png", "jpg", "jpeg", "gif", "heic", "heif", "tiff", "tif", "bmp", "webp"
  ]
  static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "avi", "mkv"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { Self.isMedia($0) }
  }

  static func isMedia(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    return imageExtensions.contains(ext) || videoExtensions.contains(ext)
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var lines: [String] = []

    for url in urls {
      guard let size = await Self.dimensions(of: url) else {
        lines.append("\(url.lastPathComponent): unreadable")
        continue
      }
      let text = "\(Int(size.width)) × \(Int(size.height))"
      lines.append(urls.count == 1 ? text : "\(url.lastPathComponent): \(text)")
    }

    return .message(lines.joined(separator: "\n"))
  }

  static func dimensions(of url: URL) async -> CGSize? {
    let ext = url.pathExtension.lowercased()

    if imageExtensions.contains(ext) {
      // Reads only the header rather than decoding the whole image.
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
            as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
      else {
        return nil
      }
      return CGSize(width: width, height: height)
    }

    guard let track = try? await AVURLAsset(url: url)
      .loadTracks(withMediaType: .video).first
    else {
      return nil
    }
    guard let size = try? await track.load(.naturalSize) else { return nil }
    return size
  }
}

/// `CTX-06` — Show the created, modified, and added dates.
@MainActor
public final class FileDatesAction: FileAction {
  public static let id: FileActionID = "file-dates"
  public static let title = "Dates"
  public static let featureIDs: [FeatureID] = ["CTX-06"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    .message(urls.map { Self.describe($0) }.joined(separator: "\n\n"))
  }

  static func describe(_ url: URL) -> String {
    let keys: Set<URLResourceKey> = [
      .creationDateKey, .contentModificationDateKey, .addedToDirectoryDateKey
    ]
    let values = try? url.resourceValues(forKeys: keys)

    let formatter = DateFormatter()
    formatter.dateStyle = .medium
    formatter.timeStyle = .short

    func line(_ label: String, _ date: Date?) -> String? {
      date.map { "\(label): \(formatter.string(from: $0))" }
    }

    let lines = [
      line("Created", values?.creationDate),
      line("Modified", values?.contentModificationDate),
      // Only set for files that arrived in a folder rather than being made there.
      line("Added", values?.addedToDirectoryDate)
    ].compactMap(\.self)

    return ([url.lastPathComponent] + lines).joined(separator: "\n")
  }
}

/// `CTX-42` / `CTX-43` — Show an app's bundle identifier and version.
@MainActor
public final class AppInfoAction: FileAction {
  public static let id: FileActionID = "app-info"
  public static let title = "App Info"
  public static let featureIDs: [FeatureID] = ["CTX-42", "CTX-43"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { $0.pathExtension == "app" }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let lines = urls.compactMap { Self.describe($0) }
    guard !lines.isEmpty else {
      throw FeatureError.failed(reason: "Could not read the app's Info.plist.")
    }
    return .message(lines.joined(separator: "\n\n"))
  }

  static func describe(_ url: URL) -> String? {
    guard let bundle = Bundle(url: url) else { return nil }

    let identifier = bundle.bundleIdentifier ?? "unknown"
    let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String

    // Marketing version and build number differ, and both matter when reporting a bug.
    let version = [short, build.map { "(\($0))" }]
      .compactMap(\.self)
      .joined(separator: " ")

    return """
    \(url.deletingPathExtension().lastPathComponent)
    Identifier: \(identifier)
    Version: \(version.isEmpty ? "unknown" : version)
    """
  }
}
