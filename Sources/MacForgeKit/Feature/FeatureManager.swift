import Foundation
import Observation
import OSLog

/// Owns the lifecycle of every feature: reads the persisted toggles, activates the
/// tweaks that should be on, and runs actions on demand.
///
/// This is the only place that calls ``Tweak/activate()`` and ``Tweak/deactivate()``,
/// so the invariant "a tweak is active if and only if its toggle is on and its
/// permissions are granted" lives in exactly one file.
@MainActor
@Observable
public final class FeatureManager {
  @ObservationIgnored
  private let registry: FeatureRegistry

  @ObservationIgnored
  private let store: SettingsStore

  @ObservationIgnored
  private let permissions: any PermissionChecking

  @ObservationIgnored
  private let log = Logger(subsystem: "com.rohindh.MacForge", category: "FeatureManager")

  /// IDs of tweaks currently activated.
  public private(set) var activeTweakIDs: Set<FeatureID> = []

  /// Why a tweak failed to activate, keyed by feature. Surfaced inline in the UI.
  public private(set) var activationFailures: [FeatureID: FeatureError] = [:]

  public init(
    registry: FeatureRegistry,
    store: SettingsStore,
    permissions: any PermissionChecking = SystemPermissionChecker()
  ) {
    self.registry = registry
    self.store = store
    self.permissions = permissions
  }

  // MARK: - Lifecycle

  /// Brings every tweak into line with its persisted toggle.
  ///
  /// Call once at launch, and again whenever permissions may have changed — a tweak
  /// that failed for a missing permission becomes activatable without its toggle
  /// changing.
  public func synchronize() {
    for (id, _) in registry.tweaks {
      apply(isEnabled: store.isEnabled(id), to: id)
    }
  }

  /// Turns a tweak on or off and persists the choice.
  public func setEnabled(_ isEnabled: Bool, for id: FeatureID) {
    store.setEnabled(isEnabled, for: id)
    apply(isEnabled: isEnabled, to: id)
  }

  public func isEnabled(_ id: FeatureID) -> Bool {
    store.isEnabled(id)
  }

  /// Deactivates every active tweak. Call on termination so taps and observers are
  /// torn down deterministically rather than at process exit.
  public func deactivateAll() {
    for id in activeTweakIDs {
      registry.tweaks[id]?.deactivate()
    }
    activeTweakIDs.removeAll()
  }

  /// Undoes everything MacForge has changed and switches every tweak off.
  ///
  /// Unlike ``deactivateAll()``, this deactivates *every* registered tweak rather than
  /// only the ones currently active. A tweak can have left a system preference changed
  /// without being active — if the app was force quit between writing the preference
  /// and recording it as active, or if a previous version enabled it. Deactivation is
  /// documented as safe to call on an inactive tweak, and doing so is the only way to
  /// pick up that orphaned state.
  public func resetAll() {
    for tweak in registry.tweaks.values {
      tweak.deactivate()
    }
    for id in registry.tweaks.keys {
      store.setEnabled(false, for: id)
    }
    activeTweakIDs.removeAll()
    activationFailures.removeAll()
    log.info("Reset every tweak and restored prior system values")
  }

  // MARK: - Actions

  /// Runs a one-shot action.
  ///
  /// - Throws: ``FeatureError/missingPermission(_:)`` if a required permission is not
  ///   granted, or whatever the action itself throws.
  public func perform(_ id: FeatureID) async throws {
    guard let action = registry.actions[id] else {
      throw FeatureError.failed(reason: "No action registered for \(id).")
    }
    if let missing = firstMissingPermission(for: type(of: action).metadata) {
      throw FeatureError.missingPermission(missing)
    }
    try await action.perform()
  }

  // MARK: - Private

  private func apply(isEnabled: Bool, to id: FeatureID) {
    guard let tweak = registry.tweaks[id] else { return }
    let isActive = activeTweakIDs.contains(id)

    guard isEnabled else {
      if isActive {
        tweak.deactivate()
        activeTweakIDs.remove(id)
      }
      activationFailures[id] = nil
      return
    }

    guard !isActive else { return }

    if let missing = firstMissingPermission(for: type(of: tweak).metadata) {
      activationFailures[id] = .missingPermission(missing)
      return
    }

    do {
      try tweak.activate()
      activeTweakIDs.insert(id)
      activationFailures[id] = nil
    } catch let error as FeatureError {
      activationFailures[id] = error
      log.error("Failed to activate \(id.rawValue, privacy: .public): \(error)")
    } catch {
      let wrapped = FeatureError.failed(reason: error.localizedDescription)
      activationFailures[id] = wrapped
      log.error("Failed to activate \(id.rawValue, privacy: .public): \(error)")
    }
  }

  private func firstMissingPermission(for metadata: FeatureMetadata) -> Permission? {
    metadata.permissions.first { !permissions.isGranted($0) }
  }
}
