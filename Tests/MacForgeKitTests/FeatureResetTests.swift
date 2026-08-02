import Testing
@testable import MacForgeKit

@MainActor
struct FeatureResetTests {
  private func makeManager(
    store: SettingsStore,
    register: (FeatureRegistry) -> Void
  ) -> FeatureManager {
    let registry = FeatureRegistry()
    register(registry)
    return FeatureManager(
      registry: registry,
      store: store,
      permissions: FakePermissionChecker()
    )
  }

  @Test func resetDeactivatesAndSwitchesOffEveryTweak() {
    StubTweak.reset()
    let store = SettingsStore(defaults: TestDefaults.make())
    let manager = makeManager(store: store) { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.resetAll()

    #expect(StubTweak.deactivateCount == 1)
    #expect(manager.activeTweakIDs.isEmpty)
    #expect(store.isEnabled(StubTweak.metadata.id) == false)
  }

  @Test func resetDeactivatesTweaksThatWereNeverActivated() {
    StubTweak.reset()
    let manager = makeManager(store: SettingsStore(defaults: TestDefaults.make())) {
      $0.register(tweak: StubTweak.self)
    }

    manager.resetAll()

    // A tweak can have left a system preference changed without being active — for
    // instance if the app was force quit mid-activation. Reset must still reach it.
    #expect(StubTweak.deactivateCount == 1)
  }

  @Test func resetClearsRecordedActivationFailures() {
    StubTweak.reset()
    StubTweak.activationError = .failed(reason: "nope")
    defer { StubTweak.reset() }

    let manager = makeManager(store: SettingsStore(defaults: TestDefaults.make())) {
      $0.register(tweak: StubTweak.self)
    }
    manager.setEnabled(true, for: StubTweak.metadata.id)
    #expect(manager.activationFailures.isEmpty == false)

    manager.resetAll()

    #expect(manager.activationFailures.isEmpty)
  }

  @Test func resetIsSafeToRunTwice() {
    StubTweak.reset()
    let manager = makeManager(store: SettingsStore(defaults: TestDefaults.make())) {
      $0.register(tweak: StubTweak.self)
    }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.resetAll()
    manager.resetAll()

    #expect(manager.activeTweakIDs.isEmpty)
  }

  @Test func resetLeavesActionsAlone() {
    StubAction.reset()
    let manager = makeManager(store: SettingsStore(defaults: TestDefaults.make())) {
      $0.register(action: StubAction.self)
    }

    manager.resetAll()

    // Actions change nothing persistently, so there is nothing for reset to undo.
    #expect(StubAction.performCount == 0)
  }

  @Test func tweaksCanBeReEnabledAfterAReset() {
    StubTweak.reset()
    let manager = makeManager(store: SettingsStore(defaults: TestDefaults.make())) {
      $0.register(tweak: StubTweak.self)
    }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.resetAll()
    manager.setEnabled(true, for: StubTweak.metadata.id)

    #expect(StubTweak.activateCount == 2)
    #expect(manager.activeTweakIDs.contains(StubTweak.metadata.id))
  }
}
