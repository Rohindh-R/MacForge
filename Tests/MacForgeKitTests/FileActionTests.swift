import AppKit
import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct FileActionTests {
  private func makeFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-actions-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  @discardableResult
  private func makeFile(_ name: String, in folder: URL, contents: String = "hello") throws -> URL {
    let url = folder.appendingPathComponent(name)
    try Data(contents.utf8).write(to: url)
    return url
  }

  private func outcome(_ action: any FileAction, _ urls: [URL]) async throws -> FileActionOutcome {
    try await action.perform(on: urls)
  }

  // MARK: - Registry

  @Test func registryCoversTheAdvertisedFeatures() {
    let registry = FileActionCatalog.makeRegistry()

    // Some checklist entries name two operations — "Open URLs / Copy URLs" is one
    // entry needing both halves — so an entry may legitimately be claimed twice.
    // What must hold is that no entry is claimed more than twice, since a third
    // claimant means an ID was copied by mistake.
    let claimed = registry.actions.flatMap { type(of: $0).featureIDs }
    let counts = Dictionary(grouping: claimed, by: { $0 }).mapValues(\.count)

    for (id, count) in counts {
      #expect(count <= 2, "\(id.rawValue) is claimed by \(count) actions")
    }
    #expect(!registry.coveredFeatureIDs.isEmpty)
  }

  @Test func actionIDsAreUnique() {
    let registry = FileActionCatalog.makeRegistry()
    let ids = registry.actions.map { type(of: $0).id }

    #expect(Set(ids).count == ids.count)
  }

  @Test func filtersActionsThatDoNotApply() throws {
    let folder = try makeFolder()
    let text = try makeFile("notes.txt", in: folder)

    let registry = FileActionCatalog.makeRegistry()
    let applicable = registry.actions(for: [text]).map { type(of: $0).id.rawValue }

    // Offering an entry that errors when clicked is worse than not offering it.
    #expect(applicable.contains("copy-path"))
    #expect(!applicable.contains("media-dimensions"))
    #expect(!applicable.contains("app-info"))
  }

  @Test func onlyViewSettingsApplyToAnEmptySelection() {
    let applicable = FileActionCatalog.makeRegistry().actions(for: [])
      .map { type(of: $0).id.rawValue }

    // Right-clicking Finder's background should still offer the view settings; an
    // action that operates on files has nothing to work on and must stay hidden.
    #expect(Set(applicable) == ["toggle-hidden-files", "invert-selection"])
  }

  @Test func fileOperationsNeedASelection() {
    let applicable = Set(
      FileActionCatalog.makeRegistry().actions(for: []).map { type(of: $0).id.rawValue }
    )

    for id in ["copy-path", "delete-immediately", "move-to", "flatten-folder"] {
      #expect(!applicable.contains(id), "\(id) must not be offered with nothing selected")
    }
  }

  // MARK: - Copy actions

  @Test func copiesPaths() async throws {
    let folder = try makeFolder()
    let one = try makeFile("a.txt", in: folder)
    let two = try makeFile("b.txt", in: folder)

    let result = try await outcome(CopyPathAction(), [one, two])

    #expect(result == .clipboard("\(one.path)\n\(two.path)"))
  }

  @Test func copiesFilenames() async throws {
    let folder = try makeFolder()
    let file = try makeFile("report.pdf", in: folder)

    #expect(try await outcome(CopyFilenameAction(), [file]) == .clipboard("report.pdf"))
  }

  @Test func markdownLinkUsesTheStemAsLabel() {
    let link = CopyMarkdownLinkAction.markdownLink(
      for: URL(fileURLWithPath: "/tmp/My Report.pdf")
    )

    #expect(link == "[My Report](file:///tmp/My%20Report.pdf)")
  }

  @Test func markdownLinkEscapesBrackets() {
    // An unescaped bracket ends the label early and breaks the link.
    let link = CopyMarkdownLinkAction.markdownLink(
      for: URL(fileURLWithPath: "/tmp/draft [v2].md")
    )

    #expect(link.hasPrefix("[draft \\[v2\\]]"))
  }

  @Test func copiesTextContents() async throws {
    let folder = try makeFolder()
    let file = try makeFile("notes.txt", in: folder, contents: "line one\nline two")

    #expect(try await outcome(CopyContentsAction(), [file])
      == .clipboard("line one\nline two"))
  }

  @Test func refusesToCopyAFolderAsContents() throws {
    let folder = try makeFolder()

    #expect(!CopyContentsAction().accepts([folder]))
  }

  @Test func refusesToCopyBinaryContents() async throws {
    let folder = try makeFolder()
    let file = folder.appendingPathComponent("blob.bin")
    try Data([0xFF, 0xFE, 0x00, 0x01]).write(to: file)

    await #expect(throws: FeatureError.self) {
      _ = try await CopyContentsAction().perform(on: [file])
    }
  }

  // MARK: - Checksums

  @Test func checksumMatchesAKnownDigest() throws {
    let folder = try makeFolder()
    let file = try makeFile("empty", in: folder, contents: "")

    // The SHA-256 of the empty input is a fixed, published value.
    #expect(try ChecksumAlgorithm.sha256.digest(of: file)
      == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
  }

  @Test func md5MatchesAKnownDigest() throws {
    let folder = try makeFolder()
    let file = try makeFile("abc", in: folder, contents: "abc")

    #expect(try ChecksumAlgorithm.md5.digest(of: file) == "900150983cd24fb0d6963f7d28e17f72")
  }

  @Test func checksumOfOneFileIsBareForPasting() async throws {
    let folder = try makeFolder()
    let file = try makeFile("a.txt", in: folder, contents: "abc")

    let result = try await outcome(CopyChecksumAction(), [file])

    guard case let .clipboard(text) = result else {
      Issue.record("expected a clipboard outcome")
      return
    }
    // A lone digest can be pasted straight into a comparison.
    #expect(!text.contains("a.txt"))
  }

  @Test func checksumOfSeveralFilesNamesEachOne() async throws {
    let folder = try makeFolder()
    let one = try makeFile("a.txt", in: folder, contents: "abc")
    let two = try makeFile("b.txt", in: folder, contents: "def")

    let result = try await outcome(CopyChecksumAction(), [one, two])

    guard case let .clipboard(text) = result else {
      Issue.record("expected a clipboard outcome")
      return
    }
    #expect(text.contains("a.txt"))
    #expect(text.contains("b.txt"))
    #expect(text.split(separator: "\n").count == 2)
  }

  @Test func everyAlgorithmProducesADigestOfTheRightLength() throws {
    let folder = try makeFolder()
    let file = try makeFile("a.txt", in: folder, contents: "abc")
    let lengths: [ChecksumAlgorithm: Int] = [
      .sha256: 64, .sha512: 128, .sha1: 40, .md5: 32
    ]

    for (algorithm, length) in lengths {
      #expect(try algorithm.digest(of: file).count == length, "\(algorithm) length")
    }
  }

  // MARK: - Size

  @Test func folderSizeSumsItsContents() throws {
    let folder = try makeFolder()
    try makeFile("a.txt", in: folder, contents: "12345")
    let nested = folder.appendingPathComponent("nested")
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    try makeFile("b.txt", in: nested, contents: "12345")

    // A folder reporting its directory-entry size instead of its contents would be
    // useless, and would not match what Finder shows.
    #expect(FileSizeAction.size(of: folder) == 10)
  }

  @Test func sizeOfAMissingFileIsZeroRatherThanAFailure() {
    let missing = URL(fileURLWithPath: "/tmp/definitely-not-here-\(UUID().uuidString)")

    #expect(FileSizeAction.size(of: missing) == 0)
  }

  // MARK: - Media

  @Test func recognisesImagesAndVideos() {
    #expect(MediaDimensionsAction.isMedia(URL(fileURLWithPath: "/tmp/a.PNG")))
    #expect(MediaDimensionsAction.isMedia(URL(fileURLWithPath: "/tmp/a.mov")))
    #expect(!MediaDimensionsAction.isMedia(URL(fileURLWithPath: "/tmp/a.txt")))
  }

  @Test func readsImageDimensionsFromTheHeader() async throws {
    let folder = try makeFolder()
    let url = folder.appendingPathComponent("swatch.png")

    // Built at an exact pixel size rather than through NSImage.lockFocus, which
    // renders at the display's backing scale and would produce a 2x bitmap. The
    // action reports true pixel dimensions, which is what "Dimensions" should mean.
    guard let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: 12,
      pixelsHigh: 7,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ), let png = bitmap.representation(using: .png, properties: [:]) else {
      Issue.record("could not build a test image")
      return
    }
    try png.write(to: url)

    let size = await MediaDimensionsAction.dimensions(of: url)
    #expect(size?.width == 12)
    #expect(size?.height == 7)
  }

  @Test func reportsNothingForAnUnreadableImage() async throws {
    let folder = try makeFolder()
    let fake = folder.appendingPathComponent("broken.png")
    try Data("not really a png".utf8).write(to: fake)

    #expect(await MediaDimensionsAction.dimensions(of: fake) == nil)
  }

  // MARK: - Surface coverage

  @Test func everyActionCarriesAtLeastOneChecklistEntry() {
    for action in FileActionCatalog.makeRegistry().actions {
      let type = type(of: action)
      #expect(!type.featureIDs.isEmpty, "\(type.id.rawValue) claims no checklist entry")
      #expect(!type.title.isEmpty, "\(type.id.rawValue) has no title")
    }
  }

  @Test func checklistEntriesUseTheExpectedPrefixes() {
    for action in FileActionCatalog.makeRegistry().actions {
      for id in type(of: action).featureIDs {
        let prefix = id.rawValue.split(separator: "-").first.map(String.init) ?? ""
        // A file action reaches the user through the context menu and the Services
        // menu, so those two prefixes are the usual ones. FIND is allowed as well:
        // the checklist lists some behaviours under Finder that are delivered this
        // way and nowhere else — inverting the selection is one action and three
        // entries. Anything outside these three means an ID was mistyped and would
        // silently tick the wrong feature.
        #expect(
          ["CTX", "SVC", "FIND"].contains(prefix),
          "\(id.rawValue) is not a CTX, SVC, or FIND entry"
        )
      }
    }
  }
}
