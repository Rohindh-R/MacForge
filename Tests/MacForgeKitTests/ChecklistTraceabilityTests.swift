import Foundation
import Testing
@testable import MacForgeKit

/// Keeps `docs/FEATURES.md` honest.
///
/// The checklist is what the website publishes and what anyone reads to decide whether
/// MacForge does what they want. A ticked box with nothing behind it is a claim about
/// software that does not exist, and it costs nothing to tick one by mistake — so the
/// link is checked here rather than trusted.
@MainActor
struct ChecklistTraceabilityTests {
  /// Prefixes whose entries are infrastructure rather than features, and so have no
  /// feature identifier in the source to point at.
  static let infrastructurePrefixes = ["CORE"]

  private static var repoRoot: URL {
    // Four levels up from Tests/MacForgeKitTests/<file>.
    URL(fileURLWithPath: #filePath)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()
  }

  private static var checklist: String {
    (try? String(contentsOf: repoRoot.appending(path: "docs/FEATURES.md"), encoding: .utf8)) ?? ""
  }

  private static func ids(ticked: Bool) -> Set<String> {
    let marker = ticked ? "[x]" : "[ ]"
    var found: Set<String> = []
    for line in checklist.split(separator: "\n") where line.hasPrefix("- \(marker) `") {
      let body = line.dropFirst("- \(marker) `".count)
      if let end = body.firstIndex(of: "`") {
        found.insert(String(body[..<end]))
      }
    }
    return found
  }

  /// Every identifier the shipping code claims, whether as a feature's own ID, as one
  /// of a file action's, or named in the comment of the feature that covers it.
  private static var claimedBySource: Set<String> {
    var claimed = Set(MacForge.makeRegistry().allMetadata.map(\.id.rawValue))
    claimed.formUnion(FileActionCatalog.shared.coveredFeatureIDs.map(\.rawValue))
    claimed.formUnion(coveredInComments)
    return claimed
  }

  /// Identifiers named in a doc comment by the feature that implements them.
  ///
  /// One feature routinely covers several checklist entries — reinterpreting a Dock
  /// click is one event tap and six entries — and the comment above it is where that
  /// is written down.
  private static var coveredInComments: Set<String> {
    guard let sources = FileManager.default.enumerator(
      at: repoRoot.appending(path: "Sources"),
      includingPropertiesForKeys: nil
    ) else {
      return []
    }
    var found: Set<String> = []
    let pattern = try? NSRegularExpression(pattern: "`([A-Z]+-[0-9]+)`")
    for case let url as URL in sources where url.pathExtension == "swift" {
      guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
      let range = NSRange(text.startIndex..., in: text)
      pattern?.enumerateMatches(in: text, range: range) { match, _, _ in
        guard let match, let captured = Range(match.range(at: 1), in: text) else { return }
        found.insert(String(text[captured]))
      }
    }
    return found
  }

  @Test func theChecklistWasActuallyFound() {
    // Everything else here passes vacuously if the file could not be read.
    #expect(!Self.checklist.isEmpty)
    #expect(Self.ids(ticked: true).count > 100)
  }

  @Test func everyTickedFeatureExistsInTheSource() {
    let claimed = Self.claimedBySource
    let missing = Self.ids(ticked: true)
      .filter { id in
        !Self.infrastructurePrefixes.contains(where: { id.hasPrefix($0 + "-") })
      }
      .filter { !claimed.contains($0) }
      .sorted()

    #expect(missing.isEmpty, "Ticked in docs/FEATURES.md with nothing in the source: \(missing)")
  }

  /// The reverse: something built but never ticked is work the website hides.
  @Test func everyRegisteredFeatureAppearsOnTheChecklist() {
    let listed = Self.ids(ticked: true).union(Self.ids(ticked: false))
    let registered = MacForge.makeRegistry().allMetadata.map(\.id.rawValue)

    // A paired feature carries a suffix — KEY-09-down belongs to KEY-09's entry.
    let unlisted = registered
      .map { $0.split(separator: "-").prefix(2).joined(separator: "-") }
      .filter { !listed.contains($0) }
      .sorted()

    #expect(unlisted.isEmpty, "Registered but absent from docs/FEATURES.md: \(unlisted)")
  }

  @Test func nothingIsBothTickedAndOpen() {
    #expect(Self.ids(ticked: true).isDisjoint(with: Self.ids(ticked: false)))
  }
}
