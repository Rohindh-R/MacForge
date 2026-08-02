import Foundation
import Observation

/// Persisted settings, backed by `UserDefaults`.
///
/// Feature toggles use dynamically-constructed keys (`feature.<id>.enabled`) because
/// there are hundreds of them and they are keyed by ``FeatureID`` rather than known
/// at compile time.
@MainActor
@Observable
public final class SettingsStore {
  /// Bumped when the persisted layout changes in a way that needs migrating.
  public static let currentSchemaVersion = 1

  private static let schemaVersionKey = "schemaVersion"

  @ObservationIgnored
  private let defaults: UserDefaults

  /// Mirrors the persisted toggles so SwiftUI observes changes.
  private var enabledCache: [FeatureID: Bool] = [:]

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    migrateIfNeeded()
  }

  // MARK: - Feature toggles

  /// Whether a tweak is enabled. Defaults to `false` — MacForge never turns a tweak on
  /// without the user asking.
  public func isEnabled(_ id: FeatureID) -> Bool {
    if let cached = enabledCache[id] {
      return cached
    }
    let value = defaults.bool(forKey: Self.enabledKey(for: id))
    enabledCache[id] = value
    return value
  }

  public func setEnabled(_ isEnabled: Bool, for id: FeatureID) {
    enabledCache[id] = isEnabled
    defaults.set(isEnabled, forKey: Self.enabledKey(for: id))
  }

  /// Every feature currently switched on.
  public func enabledFeatureIDs(among candidates: some Sequence<FeatureID>) -> [FeatureID] {
    candidates.filter { isEnabled($0) }
  }

  static func enabledKey(for id: FeatureID) -> String {
    "feature.\(id.rawValue).enabled"
  }

  // MARK: - Schema

  public private(set) var schemaVersion: Int = 0

  /// Runs migrations for a store written by an older version of MacForge.
  ///
  /// A store with no version recorded is either brand new or predates versioning; both
  /// are stamped with the current version, since v1 is the first schema.
  private func migrateIfNeeded() {
    let stored = defaults.integer(forKey: Self.schemaVersionKey)
    schemaVersion = stored

    guard stored < Self.currentSchemaVersion else {
      schemaVersion = stored
      return
    }

    // No migrations to run yet: v1 is the first schema. Future versions add their
    // steps here, each guarded on the version it upgrades from.

    defaults.set(Self.currentSchemaVersion, forKey: Self.schemaVersionKey)
    schemaVersion = Self.currentSchemaVersion
  }
}
