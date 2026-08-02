import Foundation
import ServiceManagement

/// `CORE-10` — Starting MacForge when the user logs in.
///
/// Most of what MacForge does only happens while it is running, so an app the user has
/// to remember to launch is an app whose tweaks quietly stop applying after a restart.
@MainActor
public enum LoginItem {
  /// Whether macOS will start MacForge at login.
  ///
  /// Reads the real registration rather than a preference of our own: the user can
  /// remove a login item in System Settings, and a stored boolean would then disagree
  /// with the machine.
  public static var isEnabled: Bool {
    SMAppService.mainApp.status == .enabled
  }

  /// Whether the user has to approve this in System Settings before it takes effect.
  public static var needsApproval: Bool {
    SMAppService.mainApp.status == .requiresApproval
  }

  /// Turns the login item on or off.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` when macOS refuses. The usual cause is
  ///   a build that has been moved or is unsigned, which is worth saying out loud
  ///   rather than leaving a switch that flips back on its own.
  public static func setEnabled(_ enabled: Bool) throws {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      throw FeatureError.failed(
        reason: "macOS would not \(enabled ? "add" : "remove") MacForge as a login item: "
          + error.localizedDescription
      )
    }
  }
}
