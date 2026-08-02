import AppKit
import Foundation
import Translation

/// `OCR-01` — Read text off the screen and put it on the clipboard.
@MainActor
public final class CaptureText: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "OCR-01",
    title: "Capture text from the screen",
    blurb: "Drag over any part of the screen to copy the text in it.",
    category: .textCapture,
    tags: [.highlight],
    permissions: [.screenRecording]
  )

  public init() {}

  public func perform() async throws {
    guard let image = try ScreenCapture.selectRegion() else {
      return
    }

    let lines = try await ScreenCapture.recognizeText(in: image)
    guard !lines.isEmpty else {
      throw FeatureError.failed(reason: "No text was found in that area.")
    }

    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
  }
}

/// `OCR-02` — Read text off the screen and offer a translation.
///
/// Uses the system translation sheet, which handles language download and choice, so
/// MacForge does not ship its own language list or model.
@MainActor
public final class CaptureAndTranslateText: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "OCR-02",
    title: "Capture and translate text",
    blurb: "Drag over any part of the screen to read its text and translate it.",
    category: .textCapture,
    permissions: [.screenRecording]
  )

  public init() {}

  public func perform() async throws {
    guard let image = try ScreenCapture.selectRegion() else {
      return
    }

    let lines = try await ScreenCapture.recognizeText(in: image)
    guard !lines.isEmpty else {
      throw FeatureError.failed(reason: "No text was found in that area.")
    }

    let text = lines.joined(separator: "\n")
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)

    TranslationPresenter.show(text)
  }
}

/// `OCR-03` — Read a QR code or barcode from the screen or the clipboard.
@MainActor
public final class ScanCode: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "OCR-03",
    title: "Scan a QR code or barcode",
    blurb: "Reads a code from the clipboard, or from an area you drag over.",
    category: .textCapture,
    tags: [.highlight],
    permissions: [.screenRecording]
  )

  public init() {}

  public func perform() async throws {
    // The clipboard is checked first: a code that has just been copied is the more
    // likely intent, and it saves a screen selection.
    if let payloads = try Self.scanClipboard(), !payloads.isEmpty {
      Self.copy(payloads)
      return
    }

    guard let image = try ScreenCapture.selectRegion() else {
      return
    }
    let payloads = try ScreenCapture.detectBarcodes(in: image)
    guard !payloads.isEmpty else {
      throw FeatureError.failed(reason: "No code was found in that area.")
    }
    Self.copy(payloads)
  }

  static func scanClipboard() throws -> [String]? {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [:]
    guard let images = NSPasteboard.general.readObjects(
      forClasses: [NSImage.self],
      options: options
    ) as? [NSImage], let image = images.first else {
      return nil
    }

    var rect = CGRect(origin: .zero, size: image.size)
    guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
      return nil
    }
    return try ScreenCapture.detectBarcodes(in: cgImage)
  }

  private static func copy(_ payloads: [String]) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(payloads.joined(separator: "\n"), forType: .string)
  }
}

/// `UTIL-17` — Pick a colour from the screen and copy it.
@MainActor
public final class PickColor: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-17",
    title: "Pick a colour from the screen",
    blurb: "Copies the colour under the pointer as hex, RGB, and OKLCH.",
    category: .utilities,
    tags: [.highlight],
    permissions: [.screenRecording]
  )

  public init() {}

  public func perform() async throws {
    guard let color = try ScreenCapture.pickColor() else {
      return
    }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(ColorFormatting.allFormats(color), forType: .string)
  }
}
