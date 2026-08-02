import Foundation
import KeyboardShortcuts
import OSLog

public extension KeyboardShortcuts.Name {
  /// The hotkey slot for a feature. Derived from the ID so a new action needs no
  /// hand-written shortcut name.
  static func feature(_ id: FeatureID) -> Self {
    Self("hotkey.\(id.rawValue)")
  }
}

/// Binds every registered action to a user-assignable global hotkey.
///
/// Actions get a hotkey slot automatically; tweaks do not, because a tweak has nothing
/// to invoke. Shortcuts themselves are stored by `KeyboardShortcuts`, so an unassigned
/// slot costs nothing.
@MainActor
public final class HotkeyManager {
  private let registry: FeatureRegistry
  private let features: FeatureManager
  private let log = Logger(subsystem: "com.rohindh.MacForge", category: "Hotkeys")

  /// The most recent failure from a hotkey-triggered action, for the UI to surface.
  public private(set) var lastError: FeatureError?

  public init(registry: FeatureRegistry, features: FeatureManager) {
    self.registry = registry
    self.features = features
  }

  /// Installs handlers for every registered action.
  public func bindAll() {
    for id in registry.actions.keys {
      bind(id)
    }
  }

  /// Removes every handler. Call before termination.
  public func unbindAll() {
    for id in registry.actions.keys {
      KeyboardShortcuts.disable(.feature(id))
    }
  }

  private func bind(_ id: FeatureID) {
    // Key-up rather than key-down: firing on release avoids repeat-triggering an
    // action while the key is held.
    KeyboardShortcuts.onKeyUp(for: .feature(id)) { [weak self] in
      guard let self else { return }
      Task { await self.run(id) }
    }
  }

  private func run(_ id: FeatureID) async {
    do {
      try await features.perform(id)
      lastError = nil
      // Only on success: a failed action sounding the same as a working one would
      // make the feedback worse than none.
      ShortcutFeedbackSound.playIfEnabled()
    } catch let error as FeatureError {
      lastError = error
      log.error("Hotkey action \(id.rawValue, privacy: .public) failed: \(error)")
    } catch {
      lastError = .failed(reason: error.localizedDescription)
      log.error("Hotkey action \(id.rawValue, privacy: .public) failed: \(error)")
    }
  }
}
