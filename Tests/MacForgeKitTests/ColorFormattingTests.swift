import AppKit
import Testing
@testable import MacForgeKit

/// Checks the colour conversions against values that can be looked up independently.
@MainActor
struct ColorFormattingTests {
  private func srgb(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
    NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
  }

  @Test func hexIsUppercaseAndPadded() {
    #expect(ColorFormatting.hex(srgb(0, 0, 0)) == "#000000")
    #expect(ColorFormatting.hex(srgb(1, 1, 1)) == "#FFFFFF")
    #expect(ColorFormatting.hex(srgb(1, 0, 0)) == "#FF0000")
    // A low component must keep its leading zero.
    #expect(ColorFormatting.hex(srgb(0.02, 0, 0)) == "#050000")
  }

  @Test func rgbUsesByteComponents() {
    #expect(ColorFormatting.rgb(srgb(1, 0.5, 0)) == "rgb(255, 128, 0)")
  }

  @Test func componentsAreRoundedNotTruncated() {
    // 0.5 * 255 is 127.5; truncating would give 127 and drift from what other tools
    // report for the same colour.
    #expect(ColorFormatting.rgb(srgb(0.5, 0.5, 0.5)) == "rgb(128, 128, 128)")
  }

  // MARK: - OKLCH

  @Test func blackAndWhiteHaveTheExpectedLightness() {
    // Published reference values: white is L=100%, black is L=0%, both achromatic.
    #expect(ColorFormatting.oklch(srgb(1, 1, 1)).hasPrefix("oklch(100.0% 0.000"))
    #expect(ColorFormatting.oklch(srgb(0, 0, 0)).hasPrefix("oklch(0.0% 0.000"))
  }

  @Test func pureRedMatchesTheReferenceValue() {
    // sRGB #FF0000 is oklch(62.8% 0.258 29.2) in the OKLab specification.
    let text = ColorFormatting.oklch(srgb(1, 0, 0))

    #expect(text.contains("62.8%"))
    #expect(text.contains("0.258"))
    #expect(text.contains("29."))
  }

  @Test func pureGreenAndBlueMatchTheirReferenceHues() {
    // Green sits near 142 degrees, blue near 264.
    #expect(ColorFormatting.oklch(srgb(0, 1, 0)).contains("142."))
    #expect(ColorFormatting.oklch(srgb(0, 0, 1)).contains("264."))
  }

  @Test func hueIsAlwaysPositive() {
    // atan2 returns negative angles for half the wheel; a negative hue is not valid
    // CSS and would be rejected wherever it was pasted.
    for red in stride(from: 0.0, through: 1.0, by: 0.25) {
      for green in stride(from: 0.0, through: 1.0, by: 0.25) {
        for blue in stride(from: 0.0, through: 1.0, by: 0.25) {
          let text = ColorFormatting.oklch(srgb(red, green, blue))
          #expect(!text.contains("-"), "negative component in \(text)")
        }
      }
    }
  }

  @Test func allFormatsGivesThreeLines() {
    let lines = ColorFormatting.allFormats(srgb(1, 0, 0)).split(separator: "\n")

    #expect(lines.count == 3)
    #expect(lines[0].hasPrefix("#"))
    #expect(lines[1].hasPrefix("rgb("))
    #expect(lines[2].hasPrefix("oklch("))
  }

  @Test func colorsFromAnotherSpaceAreConvertedNotRejected() {
    // A colour picked off the screen may arrive in the display's own space; forcing it
    // through sRGB is what makes the hex value comparable to what a browser shows.
    let deviceColor = NSColor(deviceRed: 1, green: 0, blue: 0, alpha: 1)

    #expect(!ColorFormatting.hex(deviceColor).isEmpty)
    #expect(ColorFormatting.hex(deviceColor).hasPrefix("#"))
  }
}
