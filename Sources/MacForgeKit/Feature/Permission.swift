import Foundation

/// A macOS privacy permission a feature needs before it can work.
///
/// Declared in ``FeatureMetadata`` so the settings UI can prompt inline, per feature,
/// rather than demanding everything at launch.
public enum Permission: String, CaseIterable, Sendable, Codable {
  case accessibility
  case inputMonitoring
  case screenRecording
  case automation
  case fullDiskAccess

  public var title: String {
    switch self {
    case .accessibility: "Accessibility"
    case .inputMonitoring: "Input Monitoring"
    case .screenRecording: "Screen Recording"
    case .automation: "Automation"
    case .fullDiskAccess: "Full Disk Access"
    }
  }

  /// Whether macOS offers a way to ask if this has been granted.
  ///
  /// Two of them do not. Automation is only knowable by sending an Apple Event and
  /// reading the error, and Full Disk Access by attempting a read — both of which have
  /// side effects, so neither is worth doing to draw a status dot. Features that need
  /// them report failure when they run instead.
  public var isCheckable: Bool {
    switch self {
    case .accessibility, .inputMonitoring, .screenRecording: true
    case .automation, .fullDiskAccess: false
    }
  }

  /// What MacForge does with it, in the user's terms rather than the API's.
  public var rationale: String {
    switch self {
    case .accessibility:
      "Read and control other apps' windows — closing a window from Mission Control, "
        + "minimizing, moving the Finder selection."
    case .inputMonitoring:
      "See key presses and clicks, so shortcuts and remapped keys can work in any app."
    case .screenRecording:
      "Read what is on screen, for capturing text and picking colours."
    case .automation:
      "Send commands to Finder and System Events for the few features macOS exposes no "
        + "other way."
    case .fullDiskAccess:
      "Reach folders macOS protects, such as another app's data."
    }
  }

  /// Deep link to the relevant System Settings pane.
  public var settingsURL: URL? {
    let anchor = switch self {
    case .accessibility: "Privacy_Accessibility"
    case .inputMonitoring: "Privacy_ListenEvent"
    case .screenRecording: "Privacy_ScreenCapture"
    case .automation: "Privacy_Automation"
    case .fullDiskAccess: "Privacy_AllFiles"
    }
    return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
  }
}
