import Foundation

/// Capture and restore for tweaks that change several preferences at once.
///
/// A tweak that writes more than one key cannot use ``DefaultsBackedTweak``, which
/// models a single preference. The capture-and-restore half is identical for all of
/// them, so it lives here; only the write differs.
@MainActor
public enum MultiKeyDefaults {
  /// Records the current value of every key before any of them is changed.
  ///
  /// Capturing all of them up front means a failure part-way through still leaves a
  /// complete record to restore from.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` if any key holds a type MacForge cannot
  ///   restore. Nothing is written in that case.
  public static func capture(
    _ keys: [String],
    in domain: SystemDefaults.Domain,
    featureID: FeatureID
  ) throws {
    var captured: [(String, PriorValue)] = []

    for key in keys {
      let prior = SystemDefaults.rawValue(key, in: domain)
      guard prior != .unsupported else {
        throw FeatureError.failed(
          reason: "\(key) holds a value MacForge cannot restore, so nothing was changed."
        )
      }
      captured.append((key, prior))
    }

    for (key, prior) in captured {
      recorder(featureID, key).captureIfNeeded(prior)
    }
  }

  /// Puts every captured key back and forgets the recordings.
  ///
  /// Runs during teardown, where a failure has nowhere useful to go, so individual
  /// restores are best effort.
  public static func restore(
    _ keys: [String],
    in domain: SystemDefaults.Domain,
    featureID: FeatureID
  ) {
    for key in keys {
      let state = recorder(featureID, key)
      defer { state.clear() }
      guard let prior = state.recorded() else {
        continue
      }
      try? SystemDefaults.restore(prior, key: key, in: domain)
    }
  }

  private static func recorder(_ featureID: FeatureID, _ key: String) -> TweakStateRecorder {
    TweakStateRecorder(featureID: featureID, key: key)
  }
}
