import AppKit
import MacForgeKit
import SwiftUI

/// Asks for a permission at the moment it turns out to be needed.
///
/// Not at launch. An app that demands Accessibility, Input Monitoring, and Screen
/// Recording before it has done anything is asking the user to take it on trust; asking
/// when they switch on the feature that needs it makes the reason obvious.
@MainActor
@Observable
final class PermissionPrompter {
  /// Permissions already asked for in this run.
  ///
  /// macOS shows its own prompt once per app and ignores every later request, so
  /// without this the second attempt would silently do nothing except throw the user
  /// into System Settings again.
  @ObservationIgnored
  private var asked: Set<Permission> = []

  @ObservationIgnored
  private var observer: (any NSObjectProtocol)?

  /// Asks for whatever a failed activation was missing.
  ///
  /// - Returns: Whether a permission was actually asked for, so callers can tell a
  ///   permission problem from a real failure.
  @discardableResult
  func promptIfNeeded(for id: FeatureID, in features: FeatureManager) -> Bool {
    guard case let .missingPermission(permission) = features.activationFailures[id] else {
      return false
    }
    // Only the first time for each permission. Several features share one, and being
    // thrown into System Settings again on every toggle would be worse than the
    // notice on the card, which stays put and says the same thing.
    guard !asked.contains(permission) else {
      return false
    }
    request(permission, then: features)
    return true
  }

  /// Asks for one permission, whether or not it has been asked for before.
  ///
  /// Pressing the button in the failure notice is a deliberate second ask, so it
  /// re-opens the pane even when the system prompt has been used up.
  func request(_ permission: Permission, then features: FeatureManager) {
    asked.insert(permission)
    PermissionRequest.request(permission)
    reSyncOnReturn(features)
  }

  /// Re-checks every feature when MacForge next comes to the front.
  ///
  /// macOS restarts an app on some permission grants and not others, so rather than
  /// assume either way, the features are re-synchronised on return from System
  /// Settings. One observer, however many permissions get asked for.
  private func reSyncOnReturn(_ features: FeatureManager) {
    guard observer == nil else {
      return
    }
    observer = NotificationCenter.default.addObserver(
      forName: NSApplication.didBecomeActiveNotification,
      object: nil,
      queue: .main
    ) { _ in
      MainActor.assumeIsolated { features.synchronize() }
    }
  }
}
