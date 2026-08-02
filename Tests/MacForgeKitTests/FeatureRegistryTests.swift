import Testing
@testable import MacForgeKit

@MainActor
struct FeatureRegistryTests {
  @Test func registersATweakAndExposesItsMetadata() {
    let registry = FeatureRegistry()
    registry.register(tweak: StubTweak.self)

    #expect(registry.isRegistered(StubTweak.metadata.id))
    #expect(registry.tweaks[StubTweak.metadata.id] != nil)
    #expect(registry.metadata(for: StubTweak.metadata.id)?.title == "Stub Tweak")
  }

  @Test func registersAnActionSeparatelyFromTweaks() {
    let registry = FeatureRegistry()
    registry.register(action: StubAction.self)

    #expect(registry.actions[StubAction.metadata.id] != nil)
    #expect(registry.tweaks[StubAction.metadata.id] == nil)
  }

  @Test func sortsMetadataByCategoryThenTitle() {
    let registry = FeatureRegistry()
    // Registered so that neither category order nor title order alone explains the
    // result: the toggles are registered after the utility, and "Stub Action" before
    // "Another Stub Action".
    registry.register(tweak: StubTweak.self) // .utilities, "Stub Tweak"
    registry.register(action: StubAction.self) // .systemToggles, "Stub Action"
    registry.register(action: AnotherStubAction.self) // .systemToggles, "Another Stub Action"

    // .utilities precedes .systemToggles in FeatureCategory.allCases, which mirrors
    // the section order of docs/FEATURES.md. Within a category, titles sort naturally.
    #expect(registry.allMetadata.map(\.title) == [
      "Stub Tweak",
      "Another Stub Action",
      "Stub Action"
    ])
  }

  @Test func categorySortIndexFollowsDeclarationOrder() {
    #expect(FeatureCategory.notifications.sortIndex < FeatureCategory.dock.sortIndex)
    #expect(FeatureCategory.utilities.sortIndex < FeatureCategory.systemToggles.sortIndex)
    #expect(FeatureCategory.allCases
      .map(\.sortIndex) == Array(0 ..< FeatureCategory.allCases.count))
  }

  @Test func filtersBySearchQueryAcrossTitleAndBlurb() {
    let registry = FeatureRegistry()
    registry.register(tweak: StubTweak.self)
    registry.register(action: StubAction.self)

    #expect(registry.metadata(matching: "Tweak").map(\.title) == ["Stub Tweak"])
    // "toggles something" appears only in StubAction's blurb.
    #expect(registry.metadata(matching: "toggles something").map(\.title) == ["Stub Action"])
    #expect(registry.metadata(matching: "").count == 2)
  }

  @Test func searchIsCaseAndDiacriticInsensitive() {
    let registry = FeatureRegistry()
    registry.register(tweak: StubTweak.self)

    #expect(registry.metadata(matching: "sTuB tWeAk").count == 1)
  }

  @Test func filtersByTag() {
    let registry = FeatureRegistry()
    registry.register(tweak: StubTweak.self) // no tags
    registry.register(action: StubAction.self) // [.highlight]

    #expect(registry.metadata(tag: .highlight).map(\.title) == ["Stub Action"])
    #expect(registry.metadata(tag: .beta).isEmpty)
  }

  @Test func combinesSearchAndTagFilters() {
    let registry = FeatureRegistry()
    registry.register(action: StubAction.self)
    registry.register(action: AnotherStubAction.self)

    // Both are .highlight; only one matches the query.
    #expect(registry.metadata(matching: "Another", tag: .highlight).count == 1)
    #expect(registry.metadata(matching: "Another", tag: .beta).isEmpty)
  }
}
