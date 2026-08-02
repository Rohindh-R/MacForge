import AppKit
import ApplicationServices
import Foundation
import IOKit.hid

/// Asking macOS for a permission.
///
/// Checking whether a permission has been granted and doing something about it being
/// missing are separate jobs, and this is the second one. Three of the five have a
/// request API that puts MacForge into the System Settings list by itself; without it
/// the user has to find the app with the `+` button, which most people never do. The
/// other two have no API at all, so the pane is opened and that is the best on offer.
@MainActor
public enum PermissionRequest {
  /// Whether macOS will show its own prompt for a permission.
  ///
  /// Where it will, asking is worth doing before opening System Settings: the prompt
  /// registers the app in the list, and it only ever appears once per app, so a later
  /// call quietly does nothing and the pane is all that is left.
  public static func hasSystemPrompt(_ permission: Permission) -> Bool {
    switch permission {
    case .accessibility, .inputMonitoring, .screenRecording: true
    case .automation, .fullDiskAccess: false
    }
  }

  /// Asks for a permission, then opens the pane where the user grants it.
  public static func request(_ permission: Permission) {
    prompt(permission)
    SystemPermissionChecker.openSettings(for: permission)
  }

  /// Triggers the system's own prompt, where there is one.
  static func prompt(_ permission: Permission) {
    switch permission {
    case .accessibility:
      AXAccess.requestPermission()
    case .inputMonitoring:
      // Returns whether it was granted; the answer is not used, because the pane is
      // opened either way and the feature re-checks when it next activates.
      _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    case .screenRecording:
      _ = CGRequestScreenCaptureAccess()
    case .automation, .fullDiskAccess:
      break
    }
  }
}
