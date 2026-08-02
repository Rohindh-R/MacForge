import Testing
@testable import MacForgeKit

@MainActor
struct FeatureManagerTests {
  /// Builds a manager over a fresh registry and an isolated defaults suite.
  ///
  /// Tests that need to inspect the store build it themselves — see
  /// ``enablingATweakPersistsTheChoice()``.
  private func makeManager(
    granted: Set<Permission> = Set(Permission.allCases),
    store: SettingsStore? = nil,
    register: (FeatureRegistry) -> Void
  ) -> FeatureManager {
    let registry = FeatureRegistry()
    register(registry)
    return FeatureManager(
      registry: registry,
      store: store ?? SettingsStore(defaults: TestDefaults.make()),
      permissions: FakePermissionChecker(granted: granted)
    )
  }

  // MARK: - Tweak lifecycle

  @Test func enablingATweakActivatesItAndPersists() {
    StubTweak.reset()
    let store = SettingsStore(defaults: TestDefaults.make())
    let manager = makeManager(store: store) { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(true, for: StubTweak.metadata.id)

    #expect(StubTweak.activateCount == 1)
    #expect(manager.activeTweakIDs.contains(StubTweak.metadata.id))
    #expect(store.isEnabled(StubTweak.metadata.id))
  }

  @Test func disablingATweakDeactivatesIt() {
    StubTweak.reset()
    let manager = makeManager { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.setEnabled(false, for: StubTweak.metadata.id)

    #expect(StubTweak.deactivateCount == 1)
    #expect(manager.activeTweakIDs.isEmpty)
  }

  @Test func enablingAnAlreadyActiveTweakDoesNotActivateTwice() {
    StubTweak.reset()
    let manager = makeManager { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.setEnabled(true, for: StubTweak.metadata.id)

    #expect(StubTweak.activateCount == 1)
  }

  @Test func disablingAnInactiveTweakDoesNotDeactivate() {
    StubTweak.reset()
    let manager = makeManager { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(false, for: StubTweak.metadata.id)

    #expect(StubTweak.deactivateCount == 0)
  }

  @Test func synchronizeActivatesTweaksThatWerePersistedAsEnabled() {
    StubTweak.reset()
    let registry = FeatureRegistry()
    registry.register(tweak: StubTweak.self)
    let store = SettingsStore(defaults: TestDefaults.make())
    store.setEnabled(true, for: StubTweak.metadata.id)

    let manager = FeatureManager(
      registry: registry,
      store: store,
      permissions: FakePermissionChecker()
    )
    manager.synchronize()

    #expect(StubTweak.activateCount == 1)
    #expect(manager.activeTweakIDs.contains(StubTweak.metadata.id))
  }

  @Test func deactivateAllTearsDownEveryActiveTweak() {
    StubTweak.reset()
    let manager = makeManager { $0.register(tweak: StubTweak.self) }

    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.deactivateAll()

    #expect(StubTweak.deactivateCount == 1)
    #expect(manager.activeTweakIDs.isEmpty)
  }

  // MARK: - Failures

  @Test func activationFailureIsRecordedAndTweakStaysInactive() {
    StubTweak.reset()
    StubTweak.activationError = .failed(reason: "nope")
    defer { StubTweak.reset() }

    let manager = makeManager { $0.register(tweak: StubTweak.self) }
    manager.setEnabled(true, for: StubTweak.metadata.id)

    #expect(manager.activeTweakIDs.isEmpty)
    #expect(manager.activationFailures[StubTweak.metadata.id] == .failed(reason: "nope"))
  }

  @Test func disablingClearsARecordedFailure() {
    StubTweak.reset()
    StubTweak.activationError = .failed(reason: "nope")
    defer { StubTweak.reset() }

    let manager = makeManager { $0.register(tweak: StubTweak.self) }
    manager.setEnabled(true, for: StubTweak.metadata.id)
    manager.setEnabled(false, for: StubTweak.metadata.id)

    #expect(manager.activationFailures[StubTweak.metadata.id] == nil)
  }

  // MARK: - Permissions

  @Test func tweakWithMissingPermissionDoesNotActivate() {
    PermissionedTweak.reset()
    let manager = makeManager(granted: []) {
      $0.register(tweak: PermissionedTweak.self)
    }

    manager.setEnabled(true, for: PermissionedTweak.metadata.id)

    #expect(PermissionedTweak.activateCount == 0)
    #expect(manager.activationFailures[PermissionedTweak.metadata.id]
      == .missingPermission(.accessibility))
  }

  @Test func tweakActivatesOnceThePermissionIsGranted() {
    PermissionedTweak.reset()
    let manager = makeManager(granted: [.accessibility]) {
      $0.register(tweak: PermissionedTweak.self)
    }

    manager.setEnabled(true, for: PermissionedTweak.metadata.id)

    #expect(PermissionedTweak.activateCount == 1)
    #expect(manager.activationFailures[PermissionedTweak.metadata.id] == nil)
  }

  @Test func actionWithMissingPermissionThrowsBeforeRunning() async {
    PermissionedAction.reset()
    let manager = makeManager(granted: []) {
      $0.register(action: PermissionedAction.self)
    }

    await #expect(throws: FeatureError.missingPermission(.automation)) {
      try await manager.perform(PermissionedAction.metadata.id)
    }
    #expect(PermissionedAction.performCount == 0)
  }

  // MARK: - Actions

  @Test func performRunsTheAction() async throws {
    StubAction.reset()
    let manager = makeManager { $0.register(action: StubAction.self) }

    try await manager.perform(StubAction.metadata.id)

    #expect(StubAction.performCount == 1)
  }

  @Test func performPropagatesTheActionsError() async {
    StubAction.reset()
    StubAction.performError = .failed(reason: "boom")
    defer { StubAction.reset() }

    let manager = makeManager { $0.register(action: StubAction.self) }

    await #expect(throws: FeatureError.failed(reason: "boom")) {
      try await manager.perform(StubAction.metadata.id)
    }
  }

  @Test func performOnAnUnregisteredIDThrows() async {
    let manager = makeManager { _ in }

    await #expect(throws: FeatureError.self) {
      try await manager.perform("NOPE-01")
    }
  }
}
