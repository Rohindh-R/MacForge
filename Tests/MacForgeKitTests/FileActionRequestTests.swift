import Foundation
import Testing
@testable import MacForgeKit

/// Covers the boundary between the sandboxed Finder extension and the host app.
///
/// Everything crossing it is attacker-adjacent in the sense that any process can hand
/// the app a URL, so decoding is tested for what it rejects as much as what it accepts.
@MainActor
struct FileActionRequestTests {
  @Test func roundTripsASingleFile() throws {
    let request = FileActionRequest(
      actionID: "copy-path",
      urls: [URL(fileURLWithPath: "/tmp/a.txt")]
    )

    let url = try #require(request.url())
    #expect(FileActionRequest.decode(url) == request)
  }

  @Test func roundTripsSeveralFiles() throws {
    let request = FileActionRequest(actionID: "copy-checksum", urls: [
      URL(fileURLWithPath: "/tmp/a.txt"),
      URL(fileURLWithPath: "/tmp/b.txt"),
      URL(fileURLWithPath: "/tmp/c.txt")
    ])

    let url = try #require(request.url())
    #expect(FileActionRequest.decode(url)?.urls.count == 3)
  }

  @Test func roundTripsAVariant() throws {
    let request = FileActionRequest(
      actionID: "copy-checksum",
      urls: [URL(fileURLWithPath: "/tmp/a.txt")],
      variant: "md5"
    )

    let url = try #require(request.url())
    #expect(FileActionRequest.decode(url)?.variant == "md5")
  }

  @Test func survivesPathsWithSpacesAndSymbols() throws {
    let awkward = [
      "/tmp/My Report (final).pdf",
      "/tmp/100% done.txt",
      "/tmp/a&b=c.txt",
      "/tmp/emoji 🎉.txt",
      "/tmp/quote'and\"double.txt"
    ]
    let request = FileActionRequest(
      actionID: "copy-path",
      urls: awkward.map { URL(fileURLWithPath: $0) }
    )

    let url = try #require(request.url())
    let decoded = try #require(FileActionRequest.decode(url))

    #expect(decoded.urls.map(\.path) == awkward)
  }

  @Test func aPathContainingASeparatorDoesNotSplit() throws {
    // Paths are repeated query items rather than one joined value precisely so a
    // filename containing the separator cannot become two paths.
    let tricky = "/tmp/a,b;c\nd.txt"
    let request = FileActionRequest(
      actionID: "copy-path",
      urls: [URL(fileURLWithPath: tricky)]
    )

    let url = try #require(request.url())
    let decoded = try #require(FileActionRequest.decode(url))

    #expect(decoded.urls.count == 1)
    #expect(decoded.urls[0].path == tricky)
  }

  // MARK: - Rejection

  @Test func rejectsTheWrongScheme() throws {
    let url = URL(string: "https://run?action=copy-path&path=/tmp/a.txt")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func rejectsTheWrongHost() throws {
    let url = URL(string: "macforge://something-else?action=copy-path&path=/tmp/a.txt")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func rejectsAMissingAction() throws {
    let url = URL(string: "macforge://run?path=/tmp/a.txt")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func rejectsAnEmptyAction() throws {
    let url = URL(string: "macforge://run?action=&path=/tmp/a.txt")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func rejectsAMissingPath() throws {
    // An action with no selection has nothing to work on and should not reach the
    // registry at all.
    let url = URL(string: "macforge://run?action=copy-path")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func rejectsAUrlWithNoQueryAtAll() throws {
    let url = URL(string: "macforge://run")
    #expect(try FileActionRequest.decode(#require(url)) == nil)
  }

  @Test func schemeMatchingIsCaseInsensitive() throws {
    // macOS normalises schemes, so an uppercase one is still ours.
    let url = try #require(URL(string: "MACFORGE://RUN?action=copy-path&path=/tmp/a.txt"))
    #expect(FileActionRequest.decode(url)?.actionID == "copy-path")
  }

  @Test func anUnknownActionDecodesButFindsNoAction() throws {
    // Decoding only parses; whether the action exists is the registry's business, and
    // it must not crash on a name it does not know.
    let url = try #require(URL(string: "macforge://run?action=not-real&path=/tmp/a.txt"))
    let request = try #require(FileActionRequest.decode(url))

    #expect(FileActionCatalog.shared.action(id: request.actionID) == nil)
  }
}
