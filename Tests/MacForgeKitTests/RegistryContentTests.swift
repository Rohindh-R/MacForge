import Testing
@testable import MacForgeKit

/// Checks the real shipping registry rather than stubs.
///
/// These catch the mistakes that are easy to make when adding a feature and invisible
/// until runtime: a duplicated ID, a malformed one, an empty description.
@MainActor
struct RegistryContentTests {
  private var registry: FeatureRegistry {
    MacForge.makeRegistry()
  }

  @Test func everyFeatureIsReachableFromMetadata() {
    let registry = MacForge.makeRegistry()
    let registered = Set(registry.tweaks.keys).union(registry.actions.keys)

    #expect(registered.count == registry.allMetadata.count)
    #expect(Set(registry.allMetadata.map(\.id)) == registered)
  }

  @Test func idsAreUniqueAndWellFormed() {
    let ids = registry.allMetadata.map(\.id)

    #expect(Set(ids).count == ids.count)
    for id in ids {
      // `PREFIX-NN` as used throughout docs/FEATURES.md, optionally with a lowercase
      // suffix. A checklist entry that names a pair of operations — "Control keyboard
      // brightness with shortcuts" needs an up and a down — is one entry but two
      // features, and each feature needs its own identifier.
      let parts = id.rawValue.split(separator: "-")
      #expect((2 ... 3).contains(parts.count), "Malformed feature ID: \(id.rawValue)")
      guard (2 ... 3).contains(parts.count) else { continue }
      #expect(
        !parts[0].isEmpty && parts[0].allSatisfy { $0.isUppercase && $0.isLetter },
        "Feature ID prefix must be uppercase letters: \(id.rawValue)"
      )
      #expect(
        parts[1].count == 2 && parts[1].allSatisfy(\.isNumber),
        "Feature ID must have two digits after the prefix: \(id.rawValue)"
      )
      if parts.count == 3 {
        #expect(
          parts[2].allSatisfy { $0.isLowercase && $0.isLetter },
          "A feature ID suffix must be lowercase letters: \(id.rawValue)"
        )
      }
    }
  }

  @Test func everyFeatureHasATitleAndBlurb() {
    for metadata in registry.allMetadata {
      #expect(!metadata.title.isEmpty, "\(metadata.id) has no title")
      #expect(!metadata.blurb.isEmpty, "\(metadata.id) has no blurb")
      // Blurbs are sentences shown under the title, not restated titles.
      #expect(metadata.blurb != metadata.title, "\(metadata.id) blurb repeats its title")
    }
  }

  @Test func noFeatureIsBothATweakAndAnAction() {
    let registry = MacForge.makeRegistry()

    #expect(Set(registry.tweaks.keys).isDisjoint(with: registry.actions.keys))
  }

  @Test func metadataIsSortedByCategoryThenTitle() {
    let metadata = registry.allMetadata

    for (lhs, rhs) in zip(metadata, metadata.dropFirst()) {
      if lhs.category == rhs.category {
        #expect(
          lhs.title.localizedStandardCompare(rhs.title) != .orderedDescending,
          "\(lhs.title) should not sort after \(rhs.title)"
        )
      } else {
        #expect(
          lhs.category.sortIndex < rhs.category.sortIndex,
          "\(lhs.category) should not sort after \(rhs.category)"
        )
      }
    }
  }

  @Test func featuresNeedingApplescriptDeclareAutomationPermission() {
    // A missing declaration means the feature fails at run time with a raw Apple Event
    // error instead of MacForge's own "needs Automation" message.
    let applescriptBacked: Set<FeatureID> = ["TOG-01", "UTIL-12", "UTIL-13"]

    for id in applescriptBacked {
      let metadata = registry.metadata(for: id)
      #expect(metadata != nil, "\(id) is not registered")
      #expect(
        metadata?.permissions.contains(.automation) == true,
        "\(id) drives AppleScript but does not declare Automation"
      )
    }
  }
}
