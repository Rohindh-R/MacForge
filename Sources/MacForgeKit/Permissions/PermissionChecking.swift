import AppKit
import ApplicationServices
import Foundation

/// Reports whether macOS privacy permissions have been granted.
///
/// Abstracted so ``FeatureManager`` can be tested without real TCC state — the system
/// implementation cannot be made to return `false` on a machine where the developer
/// has already granted everything.
@MainActor
public protocol PermissionChecking {
  func isGranted(_ permission: Permission) -> Bool
}

/// Queries the real system permission state.
@MainActor
public struct SystemPermissionChecker: PermissionChecking {
  public init() {}

  public func isGranted(_ permission: Permission) -> Bool {
    switch permission {
    case .accessibility:
      AXIsProcessTrusted()
    case .screenRecording:
      CGPreflightScreenCaptureAccess()
    case .inputMonitoring:
      IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    case .automation, .fullDiskAccess:
      // Neither exposes a preflight API. Automation state is only knowable by
      // attempting the Apple Event and reading the error; Full Disk Access only by
      // attempting a read. Features needing these report failure at activation
      // instead, via `FeatureError.missingPermission`.
      true
    }
  }

  /// Opens the System Settings pane for a permission.
  public static func openSettings(for permission: Permission) {
    guard let url = permission.settingsURL else { return }
    NSWorkspace.shared.open(url)
  }
}
