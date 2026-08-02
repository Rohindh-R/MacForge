import Darwin
import Foundation
import Testing
@testable import MacForgeKit

/// Covers recognising AirDrop arrivals.
///
/// The quarantine string is the only durable marker separating an AirDrop from a
/// browser download once both are sitting in Downloads, so parsing it correctly is
/// what stops the tweak filing the wrong files away.
@MainActor
struct AirDropTests {
  @Test func recognisesAnAirDropQuarantineString() {
    #expect(AirDropOrigin.containsAgent("0081;65a1b2c3;AirDrop;1A2B3C"))
  }

  @Test func recognisesItRegardlessOfCase() {
    #expect(AirDropOrigin.containsAgent("0081;65a1b2c3;airdrop;1A2B3C"))
  }

  @Test func rejectsABrowserDownload() {
    #expect(!AirDropOrigin.containsAgent("0081;65a1b2c3;Safari;1A2B3C"))
    #expect(!AirDropOrigin.containsAgent("0083;65a1b2c3;Google Chrome;1A2B3C"))
  }

  @Test func matchesTheAgentFieldRatherThanTheWholeString() {
    // A file downloaded from a page about AirDrop must not be mistaken for one that
    // arrived over it; the agent field is what decides.
    #expect(!AirDropOrigin.containsAgent("0081;65a1b2c3;Safari;airdrop-guide.example"))
  }

  @Test func rejectsAMalformedValue() {
    #expect(!AirDropOrigin.containsAgent(""))
    #expect(!AirDropOrigin.containsAgent("0081"))
    #expect(!AirDropOrigin.containsAgent("0081;65a1b2c3"))
  }

  @Test func readsTheAttributeFromARealFile() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-airdrop-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let file = folder.appendingPathComponent("received.pdf")
    try Data("x".utf8).write(to: file)

    #expect(!AirDropOrigin.isFromAirDrop(file))

    let value = "0081;65a1b2c3;AirDrop;1A2B3C"
    _ = value.withCString { pointer in
      setxattr(
        file.path,
        AirDropOrigin.quarantineAttribute,
        pointer,
        strlen(pointer),
        0,
        XATTR_NOFOLLOW
      )
    }

    #expect(AirDropOrigin.isFromAirDrop(file))
  }

  @Test func sheetControlsAreNotMistakenForRecipients() {
    // Pressing Cancel automatically would dismiss the share the user just started.
    for title in ["Cancel", "Done", "Close", "OK"] {
      #expect(AutoSelectAirDropTarget.controlTitles.contains(title))
    }
  }

  @Test func mapsOffersRealLanguageCodes() {
    for code in OverrideMapsLanguage.languages {
      #expect(code.count == 2, "\(code) is not a two-letter language code")
      #expect(Locale(identifier: code).language.languageCode != nil)
    }
  }
}
