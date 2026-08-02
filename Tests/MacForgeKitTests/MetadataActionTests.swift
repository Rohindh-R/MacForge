import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import MacForgeKit

/// Covers metadata stripping, which rewrites the user's image files in place.
@MainActor
struct MetadataActionTests {
  private func makeFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-meta-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  /// Writes a JPEG carrying GPS coordinates and a camera make.
  private func makeTaggedImage(in folder: URL) throws -> URL {
    let url = folder.appendingPathComponent("tagged.jpg")

    guard let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8,
      bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let jpeg = bitmap.representation(using: .jpeg, properties: [:]) else {
      throw FeatureError.failed(reason: "could not build a test image")
    }

    guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
          let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil
          )
    else {
      throw FeatureError.failed(reason: "could not build a test image")
    }

    let properties: [CFString: Any] = [
      kCGImagePropertyGPSDictionary: [
        kCGImagePropertyGPSLatitude: 51.5,
        kCGImagePropertyGPSLongitude: 0.12
      ] as [CFString: Any],
      kCGImagePropertyTIFFDictionary: [
        kCGImagePropertyTIFFMake: "MacForge Test Camera"
      ] as [CFString: Any]
    ]
    CGImageDestinationAddImageFromSource(destination, source, 0, properties as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw FeatureError.failed(reason: "could not write a test image")
    }
    return url
  }

  private func properties(of url: URL) -> [CFString: Any] {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    else {
      return [:]
    }
    return props
  }

  @Test func theFixtureActuallyCarriesMetadata() throws {
    let image = try makeTaggedImage(in: makeFolder())
    let props = properties(of: image)

    // Without this the stripping tests would pass against an image that never had
    // anything to strip.
    #expect(props[kCGImagePropertyGPSDictionary] != nil)
    #expect(props[kCGImagePropertyTIFFDictionary] != nil)
  }

  @Test func removingLocationDropsGPSAndKeepsTheRest() throws {
    let image = try makeTaggedImage(in: makeFolder())

    #expect(try ImageMetadata.strip(ImageMetadata.locationKeys, from: image))

    let props = properties(of: image)
    #expect(props[kCGImagePropertyGPSDictionary] == nil)
    // Camera make is not location data; a location-only strip must leave it.
    #expect(props[kCGImagePropertyTIFFDictionary] != nil)
  }

  @Test func removingAllDropsGPSAndCameraData() throws {
    let image = try makeTaggedImage(in: makeFolder())

    #expect(try ImageMetadata.strip(ImageMetadata.allKeys, from: image))

    let props = properties(of: image)
    #expect(props[kCGImagePropertyGPSDictionary] == nil)
    let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
    #expect(tiff?[kCGImagePropertyTIFFMake] == nil)
  }

  @Test func strippingKeepsTheImageReadable() throws {
    let image = try makeTaggedImage(in: makeFolder())
    let before = properties(of: image)

    try ImageMetadata.strip(ImageMetadata.allKeys, from: image)

    let after = properties(of: image)
    // Dimensions are the proof the pixels survived the rewrite.
    #expect(after[kCGImagePropertyPixelWidth] as? Int == before[kCGImagePropertyPixelWidth] as? Int)
    #expect(after[kCGImagePropertyPixelHeight] as? Int
      == before[kCGImagePropertyPixelHeight] as? Int)
  }

  @Test func leavesNonImagesAlone() throws {
    let folder = try makeFolder()
    let text = folder.appendingPathComponent("notes.txt")
    try Data("hello".utf8).write(to: text)

    #expect(try !ImageMetadata.strip(ImageMetadata.allKeys, from: text))
    #expect(try String(contentsOf: text, encoding: .utf8) == "hello")
  }

  @Test func noTemporaryFilesAreLeftBehind() throws {
    let folder = try makeFolder()
    let image = try makeTaggedImage(in: folder)

    try ImageMetadata.strip(ImageMetadata.allKeys, from: image)

    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(!names.contains { $0.hasPrefix(".macforge-") })
  }

  @Test func removesExtendedAttributes() throws {
    let folder = try makeFolder()
    let file = folder.appendingPathComponent("tagged.txt")
    try Data("x".utf8).write(to: file)

    let value = "test"
    _ = value.withCString { pointer in
      setxattr(file.path, "com.macforge.test", pointer, strlen(pointer), 0, XATTR_NOFOLLOW)
    }
    #expect(getxattr(file.path, "com.macforge.test", nil, 0, 0, XATTR_NOFOLLOW) >= 0)

    #expect(ImageMetadata.stripExtendedAttributes(from: file) >= 1)
    #expect(getxattr(file.path, "com.macforge.test", nil, 0, 0, XATTR_NOFOLLOW) < 0)
  }

  @Test func unquarantineDetectsAndClearsTheFlag() throws {
    let folder = try makeFolder()
    let file = folder.appendingPathComponent("download.txt")
    try Data("x".utf8).write(to: file)

    let value = "0081;00000000;Safari;"
    _ = value.withCString { pointer in
      setxattr(file.path, UnquarantineAction.attribute, pointer, strlen(pointer), 0, XATTR_NOFOLLOW)
    }

    #expect(UnquarantineAction.isQuarantined(file))
    #expect(UnquarantineAction.removeQuarantine(from: file) == 1)
    #expect(!UnquarantineAction.isQuarantined(file))
  }

  @Test func appStoreEntryOnlyOffersForStoreApps() throws {
    let folder = try makeFolder()
    let app = folder.appendingPathComponent("Direct.app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)

    // A directly-downloaded app has no receipt; offering the entry would open a
    // search that finds nothing.
    #expect(!AppStoreAction.receiptExists(app))

    let receipt = app.appendingPathComponent("Contents/_MASReceipt")
    try FileManager.default.createDirectory(at: receipt, withIntermediateDirectories: true)
    try Data().write(to: receipt.appendingPathComponent("receipt"))

    #expect(AppStoreAction.receiptExists(app))
  }
}
