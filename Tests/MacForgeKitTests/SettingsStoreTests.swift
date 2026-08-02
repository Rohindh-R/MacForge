import Testing
@testable import MacForgeKit

@MainActor
struct SettingsStoreTests {
  @Test func featuresDefaultToDisabled() {
    let store = SettingsStore(defaults: TestDefaults.make())

    #expect(store.isEnabled("ANY-01") == false)
  }

  @Test func togglesRoundTripThroughUserDefaults() {
    let defaults = TestDefaults.make()
    let store = SettingsStore(defaults: defaults)

    store.setEnabled(true, for: "TOG-01")

    // Read back through a fresh store to prove it persisted rather than being cached.
    let reloaded = SettingsStore(defaults: defaults)
    #expect(reloaded.isEnabled("TOG-01"))
  }

  @Test func togglesAreIndependentPerFeature() {
    let store = SettingsStore(defaults: TestDefaults.make())

    store.setEnabled(true, for: "A-01")

    #expect(store.isEnabled("A-01"))
    #expect(store.isEnabled("B-01") == false)
  }

  @Test func disablingPersists() {
    let defaults = TestDefaults.make()
    let store = SettingsStore(defaults: defaults)

    store.setEnabled(true, for: "TOG-01")
    store.setEnabled(false, for: "TOG-01")

    #expect(SettingsStore(defaults: defaults).isEnabled("TOG-01") == false)
  }

  @Test func enabledFeatureIDsFiltersToEnabledOnly() {
    let store = SettingsStore(defaults: TestDefaults.make())
    store.setEnabled(true, for: "A-01")
    store.setEnabled(true, for: "C-01")

    let enabled = store.enabledFeatureIDs(among: ["A-01", "B-01", "C-01"] as [FeatureID])

    #expect(Set(enabled) == Set(["A-01", "C-01"] as [FeatureID]))
  }

  @Test func keyNamespaceIsStable() {
    // Persisted format — changing this silently resets every user's settings.
    #expect(SettingsStore.enabledKey(for: "TOG-01") == "feature.TOG-01.enabled")
  }

  // MARK: - Schema

  @Test func freshStoreIsStampedWithTheCurrentSchemaVersion() {
    let store = SettingsStore(defaults: TestDefaults.make())

    #expect(store.schemaVersion == SettingsStore.currentSchemaVersion)
  }

  @Test func existingSchemaVersionIsNotDowngraded() {
    let defaults = TestDefaults.make()
    let future = SettingsStore.currentSchemaVersion + 1
    defaults.set(future, forKey: "schemaVersion")

    let store = SettingsStore(defaults: defaults)

    // A store written by a newer MacForge must be left alone, not stamped backwards.
    #expect(store.schemaVersion == future)
    #expect(defaults.integer(forKey: "schemaVersion") == future)
  }
}
