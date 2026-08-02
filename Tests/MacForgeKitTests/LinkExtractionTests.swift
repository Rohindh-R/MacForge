import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct LinkExtractionTests {
  @Test func findsPlainLinks() {
    let links = LinkExtraction.urls(in: "See https://example.com for details.")

    #expect(links.map(\.absoluteString) == ["https://example.com"])
  }

  @Test func keepsDocumentOrder() {
    let text = "First https://b.example then https://a.example"
    let links = LinkExtraction.urls(in: text)

    // The first link in a document is usually the one the reader wants; sorting
    // would bury it.
    #expect(links.map(\.host) == ["b.example", "a.example"])
  }

  @Test func removesDuplicates() {
    let text = "https://example.com and again https://example.com"

    #expect(LinkExtraction.urls(in: text).count == 1)
  }

  @Test func ignoresNonWebSchemes() {
    let text = "mailto:someone@example.com and ftp://files.example.com and tel:+123"

    // "Open the URLs in this file" rarely means launching a mail composer.
    #expect(LinkExtraction.urls(in: text).isEmpty)
  }

  @Test func findsSeveralAcrossLines() {
    let text = """
    http://one.example
    nothing here
    https://two.example/path?query=1
    """

    #expect(LinkExtraction.urls(in: text).count == 2)
  }

  @Test func handlesTextWithNoLinks() {
    #expect(LinkExtraction.urls(in: "just some words").isEmpty)
    #expect(LinkExtraction.urls(in: "").isEmpty)
  }

  @Test func readsTextFilesAndRefusesLargeOnes() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-links-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

    let small = folder.appendingPathComponent("small.txt")
    try Data("https://example.com".utf8).write(to: small)
    #expect(LinkExtraction.text(of: small) != nil)

    let big = folder.appendingPathComponent("big.txt")
    try Data(repeating: 0x41, count: 2048).write(to: big)
    // Reading a huge file into memory to scan for links would stall the app.
    #expect(LinkExtraction.text(of: big, limit: 1024) == nil)
  }

  @Test func refusesBinaryFiles() throws {
    let folder = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-links-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let blob = folder.appendingPathComponent("blob.bin")
    try Data([0xFF, 0xFE, 0x00]).write(to: blob)

    #expect(LinkExtraction.text(of: blob) == nil)
  }

  @Test func openingManyLinksNeedsConfirmation() {
    // Opening fifty tabs without asking would be indistinguishable from a bug.
    #expect(OpenURLsAction.confirmationThreshold > 0)
    #expect(OpenURLsAction.confirmationThreshold <= 20)
  }
}
