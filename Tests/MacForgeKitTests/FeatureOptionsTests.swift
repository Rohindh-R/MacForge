import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct FeatureOptionsTests {
  private func makeOptions(_ defaults: UserDefaults) -> FeatureOptions {
    FeatureOptions(featureID: "UTIL-06", defaults: defaults)
  }

  @Test func fallsBackToTheDeclaredDefault() {
    let options = makeOptions(TestDefaults.make())

    #expect(options.integer("interval", default: 300) == 300)
  }

  @Test func storedValuesWin() {
    let options = makeOptions(TestDefaults.make())

    options.setInteger(60, for: "interval")

    #expect(options.integer("interval", default: 300) == 60)
  }

  @Test func zeroIsStoredRatherThanTreatedAsUnset() {
    let options = makeOptions(TestDefaults.make())

    options.setInteger(0, for: "interval")

    // `UserDefaults.integer(forKey:)` returns 0 for a missing key too, so the presence
    // of the key has to be checked separately or a deliberate 0 reads as "unset".
    #expect(options.integer("interval", default: 300) == 0)
  }

  @Test func optionsAreNamespacedPerFeature() {
    let defaults = TestDefaults.make()
    let first = FeatureOptions(featureID: "UTIL-06", defaults: defaults)
    let second = FeatureOptions(featureID: "MEDIA-11", defaults: defaults)

    first.setInteger(60, for: "interval")

    #expect(first.integer("interval", default: 300) == 60)
    #expect(second.integer("interval", default: 300) == 300)
  }

  @Test func keyNamespaceIsStable() {
    // Persisted format — changing this discards every user's chosen option.
    #expect(makeOptions(TestDefaults.make()).key("interval")
      == "feature.UTIL-06.option.interval")
  }

  @Test func resetRestoresDefaults() {
    let options = makeOptions(TestDefaults.make())
    let declared = [
      FeatureOption(
        id: "interval",
        title: "Clear after",
        kind: .duration(default: 300, choices: [60])
      )
    ]

    options.setInteger(60, for: "interval")
    options.reset(declared)

    #expect(options.integer("interval", default: 300) == 300)
  }

  @Test func urlsRoundTrip() {
    let options = makeOptions(TestDefaults.make())
    let folder = URL(fileURLWithPath: "/Users/someone/Downloads")

    options.setURL(folder, for: "folder")
    #expect(options.url("folder")?.path == folder.path)

    options.setURL(nil, for: "folder")
    #expect(options.url("folder") == nil)
  }

  @Test func everyShippedOptionHasAUsableDefault() {
    for metadata in MacForge.makeRegistry().allMetadata {
      for option in metadata.options {
        switch option.kind {
        case let .duration(value, choices):
          #expect(choices.contains(value), "\(metadata.id).\(option.id) default is not offered")
          #expect(value > 0, "\(metadata.id).\(option.id) default must be positive")
        case let .number(value, range):
          #expect(range.contains(value), "\(metadata.id).\(option.id) default is out of range")
        case .folder:
          break
        }
      }
    }
  }
}
