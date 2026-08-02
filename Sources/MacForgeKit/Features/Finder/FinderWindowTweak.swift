import AppKit
import Foundation

/// `FIND-12` — Open a window when Finder is activated with none open.
///
/// Clicking the Finder icon with every window closed normally does nothing visible.
/// This opens the home folder instead, which is what the click was asking for.
@MainActor
public final class NewFinderWindowOnActivate: Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-12",
    title: "Open a Finder window when none are open",
    blurb: "Activating Finder with no windows opens your home folder.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.automation]
  )

  private var observer: NSObjectProtocol?

  public init() {}

  public func activate() throws {
    guard observer == nil else {
      return
    }

    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { notification in
      let key = NSWorkspace.applicationUserInfoKey
      guard
        let app = notification.userInfo?[key] as? NSRunningApplication,
        app.bundleIdentifier == "com.apple.finder"
      else {
        return
      }
      MainActor.assumeIsolated { Self.openHomeIfNoWindows() }
    }
  }

  public func deactivate() {
    guard let observer else {
      return
    }
    NSWorkspace.shared.notificationCenter.removeObserver(observer)
    self.observer = nil
  }

  /// Counts Finder's windows and opens the home folder when there are none.
  ///
  /// Finder's window count is only reachable over Apple Events; `NSWorkspace` reports
  /// which app is frontmost but nothing about another app's windows.
  static func openHomeIfNoWindows() {
    let source = """
    tell application "Finder"
      if (count of windows) is 0 then
        make new Finder window to home
      end if
    end tell
    """
    // Failure here means Automation was declined, which the settings UI already
    // surfaces; retrying on every activation would be noise.
    try? AppleScriptRunner.run(source)
  }
}
