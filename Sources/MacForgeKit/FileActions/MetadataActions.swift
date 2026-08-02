import AppKit
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// `CTX-25` / `SVC-12` — Set the modified date to now.
@MainActor
public final class UpdateModifiedDateAction: FileAction {
  public static let id: FileActionID = "update-modified-date"
  public static let title = "Update Modified Date"
  public static let featureIDs: [FeatureID] = ["CTX-25", "SVC-12"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let now = Date()
    for url in urls {
      do {
        try FileManager.default.setAttributes(
          [.modificationDate: now],
          ofItemAtPath: url.path
        )
      } catch {
        throw FeatureError.failed(
          reason: "Could not touch \(url.lastPathComponent): \(error.localizedDescription)"
        )
      }
    }
    return .silent
  }
}

/// Metadata stripping shared by the two removal actions.
public enum ImageMetadata {
  /// Metadata dictionaries that carry where and when a photo was taken.
  ///
  /// Computed rather than stored: `CFString` is not Sendable, so a static constant
  /// would be shared mutable state as far as the compiler is concerned.
  static var locationKeys: [CFString] {
    [kCGImagePropertyGPSDictionary]
  }

  /// Everything worth stripping for a full clean.
  static var allKeys: [CFString] {
    [
      kCGImagePropertyGPSDictionary,
      kCGImagePropertyExifDictionary,
      kCGImagePropertyExifAuxDictionary,
      kCGImagePropertyIPTCDictionary,
      kCGImagePropertyTIFFDictionary,
      kCGImagePropertyMakerAppleDictionary
    ]
  }

  /// Rewrites an image without the named metadata dictionaries.
  ///
  /// Writes to a temporary file and swaps it in only on success, so a failure part-way
  /// through cannot leave a truncated image where the original was.
  ///
  /// - Returns: `true` if the file was rewritten, `false` if it is not an image.
  @discardableResult
  public static func strip(_ keys: [CFString], from url: URL) throws -> Bool {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let type = CGImageSourceGetType(source),
          CGImageSourceGetCount(source) > 0
    else {
      return false
    }

    let temporary = url.deletingLastPathComponent()
      .appendingPathComponent(".macforge-\(UUID().uuidString)")

    guard let destination = CGImageDestinationCreateWithURL(
      temporary as CFURL,
      type,
      CGImageSourceGetCount(source),
      nil
    ) else {
      throw FeatureError.failed(reason: "Could not rewrite \(url.lastPathComponent).")
    }

    for index in 0 ..< CGImageSourceGetCount(source) {
      var properties = (CGImageSourceCopyPropertiesAtIndex(source, index, nil)
        as? [CFString: Any]) ?? [:]

      // kCFNull rather than removal: CGImageDestination treats an explicit null as
      // "drop this", whereas an absent key means "keep whatever the source had".
      for key in keys {
        properties[key] = kCFNull
      }

      CGImageDestinationAddImageFromSource(destination, source, index, properties as CFDictionary)
    }

    guard CGImageDestinationFinalize(destination) else {
      try? FileManager.default.removeItem(at: temporary)
      throw FeatureError.failed(reason: "Could not write \(url.lastPathComponent).")
    }

    do {
      _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
    } catch {
      try? FileManager.default.removeItem(at: temporary)
      throw FeatureError.failed(
        reason: "Could not replace \(url.lastPathComponent): \(error.localizedDescription)"
      )
    }
    return true
  }

  /// Removes every extended attribute from a file.
  @discardableResult
  public static func stripExtendedAttributes(from url: URL) -> Int {
    let size = listxattr(url.path, nil, 0, XATTR_NOFOLLOW)
    guard size > 0 else { return 0 }

    var buffer = [CChar](repeating: 0, count: size)
    guard listxattr(url.path, &buffer, size, XATTR_NOFOLLOW) == size else { return 0 }

    var removed = 0
    // The buffer is a run of NUL-terminated names.
    var start = 0
    for index in 0 ..< size where buffer[index] == 0 {
      let bytes = buffer[start ..< index].map { UInt8(bitPattern: $0) }
      start = index + 1

      // An attribute name that is not valid UTF-8 cannot be passed to removexattr,
      // so it is skipped rather than mangled.
      guard let name = String(bytes: bytes, encoding: .utf8), !name.isEmpty else {
        continue
      }
      if removexattr(url.path, name, XATTR_NOFOLLOW) == 0 {
        removed += 1
      }
    }
    return removed
  }
}

/// `CTX-37` — Strip GPS data from images.
@MainActor
public final class RemoveLocationMetadataAction: FileAction {
  public static let id: FileActionID = "remove-location-metadata"
  public static let title = "Remove Location Metadata"
  public static let featureIDs: [FeatureID] = ["CTX-37"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { MediaDimensionsAction.isMedia($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var stripped = 0
    for url in urls where try ImageMetadata.strip(ImageMetadata.locationKeys, from: url) {
      stripped += 1
    }
    return .message("Removed location data from \(stripped) image(s).")
  }
}

/// `CTX-38` — Strip all metadata from images, including extended attributes.
@MainActor
public final class RemoveAllMetadataAction: FileAction {
  public static let id: FileActionID = "remove-all-metadata"
  public static let title = "Remove All Metadata"
  public static let featureIDs: [FeatureID] = ["CTX-38"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    var stripped = 0
    for url in urls {
      // Extended attributes apply to any file; the image rewrite only to images.
      ImageMetadata.stripExtendedAttributes(from: url)
      if try ImageMetadata.strip(ImageMetadata.allKeys, from: url) {
        stripped += 1
      }
    }
    return .message("Cleaned \(urls.count) item(s); rewrote \(stripped) image(s).")
  }
}

/// `CTX-01` / `SVC-18` — Make an empty text file in the selected folder.
@MainActor
public final class NewTextFileAction: FileAction {
  public static let id: FileActionID = "new-text-file"
  public static let title = "New Text File"
  public static let featureIDs: [FeatureID] = ["CTX-01", "SVC-18"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0])
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let file = FolderHousekeeping.nonCollidingDestination(
      urls[0].appendingPathComponent("untitled.txt")
    )
    do {
      try Data().write(to: file)
    } catch {
      throw FeatureError.failed(reason: error.localizedDescription)
    }
    NSWorkspace.shared.activateFileViewerSelecting([file])
    return .silent
  }
}
