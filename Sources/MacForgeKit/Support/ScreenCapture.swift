import AppKit
import CoreImage
import Foundation
import Vision

/// Grabbing a region of the screen and reading what is in it.
///
/// Capture goes through `screencapture` in interactive mode rather than
/// ScreenCaptureKit, because the system tool already provides the selection UI, the
/// crosshair, and the escape-to-cancel behaviour users expect.
@MainActor
public enum ScreenCapture {
  /// Lets the user drag out a region and returns the image.
  ///
  /// - Returns: `nil` if the selection was cancelled, which is a choice rather than a
  ///   failure and should not surface as an error.
  public static func selectRegion() throws -> CGImage? {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-capture-\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: file) }

    // -i interactive, -s region select, -x silent, -o no shadow.
    do {
      try Shell.run("/usr/sbin/screencapture", ["-i", "-s", "-x", "-o", file.path])
    } catch {
      throw FeatureError.missingPermission(.screenRecording)
    }

    guard FileManager.default.fileExists(atPath: file.path),
          let source = CGImageSourceCreateWithURL(file as CFURL, nil),
          CGImageSourceGetCount(source) > 0
    else {
      return nil
    }
    return CGImageSourceCreateImageAtIndex(source, 0, nil)
  }

  /// Reads the text in an image.
  ///
  /// - Returns: Recognised lines, in reading order.
  public static func recognizeText(in image: CGImage) async throws -> [String] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Language correction helps prose and hurts code and identifiers; accuracy on
    // arbitrary screen content matters more than dictionary fit.
    request.usesLanguageCorrection = false

    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    do {
      try handler.perform([request])
    } catch {
      throw FeatureError.failed(reason: "Could not read the image: \(error.localizedDescription)")
    }

    let observations = request.results ?? []
    return observations.compactMap { $0.topCandidates(1).first?.string }
  }

  /// Reads any barcodes or QR codes in an image.
  public static func detectBarcodes(in image: CGImage) throws -> [String] {
    let request = VNDetectBarcodesRequest()
    let handler = VNImageRequestHandler(cgImage: image, options: [:])

    do {
      try handler.perform([request])
    } catch {
      throw FeatureError.failed(reason: "Could not scan the image: \(error.localizedDescription)")
    }

    return (request.results ?? []).compactMap(\.payloadStringValue)
  }

  /// The colour of a single screen pixel.
  public static func pickColor() throws -> NSColor? {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-pick-\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: file) }

    // A one-pixel region: the crosshair reports the exact point the user clicks.
    do {
      try Shell.run("/usr/sbin/screencapture", ["-i", "-s", "-x", "-o", file.path])
    } catch {
      throw FeatureError.missingPermission(.screenRecording)
    }

    guard let image = NSImage(contentsOf: file),
          let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0
    else {
      return nil
    }
    return bitmap.colorAt(x: 0, y: 0)
  }
}

/// Colour formatting shared by the picker.
public enum ColorFormatting {
  /// `#RRGGBB`, uppercase.
  public static func hex(_ color: NSColor) -> String {
    let rgb = color.usingColorSpace(.sRGB) ?? color
    let red = Int((rgb.redComponent * 255).rounded())
    let green = Int((rgb.greenComponent * 255).rounded())
    let blue = Int((rgb.blueComponent * 255).rounded())
    return String(format: "#%02X%02X%02X", red, green, blue)
  }

  /// `rgb(r, g, b)` with 0–255 components.
  public static func rgb(_ color: NSColor) -> String {
    let converted = color.usingColorSpace(.sRGB) ?? color
    let red = Int((converted.redComponent * 255).rounded())
    let green = Int((converted.greenComponent * 255).rounded())
    let blue = Int((converted.blueComponent * 255).rounded())
    return "rgb(\(red), \(green), \(blue))"
  }

  /// `oklch(L% C H)`, the CSS form.
  ///
  /// Converts sRGB to linear, then to OKLab, then to cylindrical coordinates. The
  /// matrices are the ones from the OKLab specification.
  public static func oklch(_ color: NSColor) -> String {
    let rgb = color.usingColorSpace(.sRGB) ?? color

    func linear(_ value: CGFloat) -> Double {
      let value = Double(value)
      return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    let red = linear(rgb.redComponent)
    let green = linear(rgb.greenComponent)
    let blue = linear(rgb.blueComponent)

    let longWave = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
    let medium = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
    let shortWave = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)

    let lightness = 0.2104542553 * longWave + 0.7936177850 * medium - 0.0040720468 * shortWave
    let aAxis = 1.9779984951 * longWave - 2.4285922050 * medium + 0.4505937099 * shortWave
    let bAxis = 0.0259040371 * longWave + 0.7827717662 * medium - 0.8086757660 * shortWave

    let chroma = sqrt(aAxis * aAxis + bAxis * bAxis)
    var hue = atan2(bAxis, aAxis) * 180 / .pi
    if hue < 0 {
      hue += 360
    }

    return String(format: "oklch(%.1f%% %.3f %.1f)", lightness * 100, chroma, hue)
  }

  /// All three forms, one per line.
  public static func allFormats(_ color: NSColor) -> String {
    [hex(color), rgb(color), oklch(color)].joined(separator: "\n")
  }
}
