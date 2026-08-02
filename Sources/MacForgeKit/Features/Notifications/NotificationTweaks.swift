import AppKit
import ApplicationServices
import Foundation

/// Reaching the notification banners through Accessibility.
///
/// Notification Centre publishes each banner as a window of its own, which is the only
/// handle available — there is no API for dismissing notifications.
@MainActor
public enum NotificationCentre {
  static let bundleID = "com.apple.notificationcenterui"

  /// Banner windows currently on screen, newest first.
  ///
  /// Widgets live in the same process and appear as windows too, so they are excluded
  /// by their lack of a close action.
  public static func banners() -> [AXUIElement] {
    guard let process = NSWorkspace.shared.runningApplications
      .first(where: { $0.bundleIdentifier == bundleID })
    else {
      return []
    }
    let app = AXUIElementCreateApplication(process.processIdentifier)
    guard let windows = AXAccess.value(app, kAXWindowsAttribute) as? [AXUIElement] else {
      return []
    }
    return windows.filter { hasDismissAction($0) }
  }

  /// Whether an element offers a way to be dismissed.
  ///
  /// A widget is a window in the same process but cannot be closed, which is what
  /// separates the two without depending on titles that change with the locale.
  static func hasDismissAction(_ element: AXUIElement) -> Bool {
    !dismissActions(of: element).isEmpty || closeButton(of: element) != nil
  }

  static func dismissActions(of element: AXUIElement) -> [String] {
    var names: CFArray?
    guard AXUIElementCopyActionNames(element, &names) == .success,
          let actions = names as? [String]
    else {
      return []
    }
    return actions.filter { $0 == "AXCancel" || $0 == kAXPressAction as String }
  }

  static func closeButton(of element: AXUIElement) -> AXUIElement? {
    AXAccess.value(element, kAXCloseButtonAttribute)
      .map { unsafeDowncast($0, to: AXUIElement.self) }
  }

  /// Dismisses one banner.
  @discardableResult
  public static func dismiss(_ banner: AXUIElement) -> Bool {
    // The close button is tried first: pressing the banner itself activates it and
    // opens whatever posted it, which is the opposite of dismissing.
    if let close = closeButton(of: banner) {
      let pressed = AXUIElementPerformAction(close, kAXPressAction as CFString)
      if pressed == .success {
        return true
      }
    }
    return dismissActions(of: banner).contains { action in
      AXUIElementPerformAction(banner, action as CFString) == .success
    }
  }

  /// Activates one banner, as clicking it would.
  @discardableResult
  public static func activate(_ banner: AXUIElement) -> Bool {
    AXUIElementPerformAction(banner, kAXPressAction as CFString) == .success
  }
}

/// `NOTIF-01` — Clear every notification on screen.
@MainActor
public final class ClearNotifications: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "NOTIF-01",
    title: "Clear all notifications",
    blurb: "Dismisses every banner currently on screen.",
    category: .notifications,
    tags: [.highlight, .fragile],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }

    let banners = NotificationCentre.banners()
    guard !banners.isEmpty else {
      throw FeatureError.failed(reason: "There are no notifications on screen.")
    }
    for banner in banners {
      NotificationCentre.dismiss(banner)
    }
  }
}

/// `NOTIF-02` — Click the topmost notification.
@MainActor
public final class ClickTopNotification: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "NOTIF-02",
    title: "Open the top notification",
    blurb: "Activates the newest banner, as clicking it would.",
    category: .notifications,
    tags: [.fragile],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    guard let top = NotificationCentre.banners().first else {
      throw FeatureError.failed(reason: "There are no notifications on screen.")
    }
    NotificationCentre.activate(top)
  }
}

/// `APP-07` — Dismiss the Shortcuts "Running your automation" banner automatically.
///
/// Shortcuts posts it every time an automation fires, which for anyone using MacForge's
/// own Shortcuts actions is constantly.
@MainActor
public final class DismissShortcutsBanners: Tweak {
  public static let metadata = FeatureMetadata(
    id: "APP-07",
    title: "Dismiss Shortcuts automation banners",
    blurb: "Clears the \"Running your automation\" notification as soon as it appears.",
    category: .apps,
    tags: [.fragile],
    permissions: [.accessibility]
  )

  /// Titles Shortcuts uses for the banner, across localisations seen so far.
  ///
  /// Matched on the app name rather than the message, which is localised; the app name
  /// is not.
  static let shortcutsAppNames = ["Shortcuts", "Raccourcis", "Kurzbefehle", "Atajos"]

  private var timer: Timer?

  public init() {}

  public func activate() throws {
    guard timer == nil else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }

    // Notification Centre posts nothing observable, so banners are sampled. One second
    // is fast enough that the banner barely registers and slow enough to cost nothing.
    let timer = Timer(timeInterval: 1, repeats: true) { _ in
      MainActor.assumeIsolated { Self.dismissShortcutsBanners() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  public func deactivate() {
    timer?.invalidate()
    timer = nil
  }

  static func dismissShortcutsBanners() {
    for banner in NotificationCentre.banners() where isFromShortcuts(banner) {
      NotificationCentre.dismiss(banner)
    }
  }

  static func isFromShortcuts(_ banner: AXUIElement) -> Bool {
    let title = AXAccess.string(banner, kAXTitleAttribute) ?? ""
    return shortcutsAppNames.contains { title.localizedCaseInsensitiveContains($0) }
  }
}
