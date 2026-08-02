import Foundation

/// A tweak that works by changing one value in another app's preference domain.
///
/// Most of the low-risk macOS tweaks have this exact shape, so conforming types supply
/// three static values and get activation, restoration, and state tracking for free.
///
/// Disabling restores whatever the setting held beforehand, with its original type,
/// rather than assuming a default — so MacForge does not quietly overwrite or retype a
/// preference the user set themselves.
@MainActor
public protocol DefaultsBackedTweak: Tweak {
  static var domain: SystemDefaults.Domain { get }
  static var key: String { get }

  /// The value written while the tweak is on.
  static var activeValue: Bool { get }
}

public extension DefaultsBackedTweak {
  static var activeValue: Bool {
    true
  }

  var recorder: TweakStateRecorder {
    TweakStateRecorder(featureID: Self.metadata.id)
  }

  /// Records the current value so ``deactivate()`` can put it back.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` if the existing value is a type
  ///   MacForge cannot record. Refusing is deliberate: activating anyway would
  ///   overwrite something that could never be restored.
  func capturePriorValue() throws {
    let prior = SystemDefaults.rawValue(Self.key, in: Self.domain)
    guard prior != .unsupported else {
      throw FeatureError.failed(
        reason: "\(Self.key) holds a value MacForge cannot restore, so it was left alone."
      )
    }
    recorder.captureIfNeeded(prior)
  }

  func activate() throws {
    try capturePriorValue()
    try SystemDefaults.setBool(Self.activeValue, key: Self.key, in: Self.domain)
  }

  func deactivate() {
    let state = recorder
    defer { state.clear() }

    // Nothing recorded means activation never completed, so there is nothing to undo.
    guard let prior = state.recorded() else {
      return
    }

    // Teardown runs during termination, where a failure has nowhere useful to go. The
    // preference simply stays as MacForge left it and is restored on the next attempt.
    try? SystemDefaults.restore(prior, key: Self.key, in: Self.domain)
  }
}
