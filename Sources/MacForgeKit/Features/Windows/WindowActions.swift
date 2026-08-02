import AppKit
import Foundation

/// Which windows an action applies to.
///
/// Separated from the Accessibility calls so the selection rules can be tested against
/// a list rather than against whatever happens to be open.
public enum WindowSelection {
  /// The facts about one window that the selection rules need.
  public struct Candidate: Equatable, Sendable {
    public let id: Int
    public let isMinimized: Bool
    public let ownerPID: pid_t

    public init(id: Int, isMinimized: Bool, ownerPID: pid_t) {
      self.id = id
      self.isMinimized = isMinimized
      self.ownerPID = ownerPID
    }
  }

  /// Windows to minimise, given every window and the one in focus.
  ///
  /// - Parameter keepingFocused: When true the focused window is left alone, which is
  ///   what "all except frontmost" means.
  public static func toMinimize(
    from windows: [Candidate],
    focusedID: Int?,
    keepingFocused: Bool
  ) -> [Int] {
    windows
      // Already minimised windows are skipped: asking again is a wasted round trip
      // and, on some apps, un-minimises them.
      .filter { !$0.isMinimized }
      .filter { !keepingFocused || $0.id != focusedID }
      .map(\.id)
  }

  /// Windows of one app to minimise, keeping the focused one.
  public static func toMinimizeInApp(
    from windows: [Candidate],
    ownerPID: pid_t,
    focusedID: Int?
  ) -> [Int] {
    windows
      .filter { $0.ownerPID == ownerPID }
      .filter { !$0.isMinimized }
      .filter { $0.id != focusedID }
      .map(\.id)
  }

  /// Windows to restore.
  public static func toUnminimize(
    from windows: [Candidate]
  ) -> [Int] {
    windows.filter(\.isMinimized).map(\.id)
  }
}

/// Shared plumbing for the window actions.
@MainActor
enum WindowActionSupport {
  static func requireAccessibility() throws {
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
  }

  /// Minimises every open window, optionally sparing the focused one.
  static func minimizeAll(keepingFocused: Bool) throws {
    try requireAccessibility()

    let focused = AXAccess.focusedWindow()
    for window in AXAccess.allWindows(includingMinimized: false) {
      if keepingFocused, Self.isSame(window, focused) {
        continue
      }
      window.setMinimized(true)
    }
  }

  /// Two AXWindows refer to the same window when they share an owner and a title.
  ///
  /// AXUIElement has no stable identity across copies, so this is the available
  /// comparison. A duplicate title within one app is possible but rare, and the cost
  /// is sparing one extra window rather than anything harmful.
  static func isSame(_ lhs: AXWindow, _ rhs: AXWindow?) -> Bool {
    guard let rhs else { return false }
    return lhs.ownerPID == rhs.ownerPID && lhs.title == rhs.title
  }
}

/// `WIN-03` — Minimise every open window.
@MainActor
public final class MinimizeAllWindows: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-03",
    title: "Minimize all windows",
    blurb: "Sends every open window to the Dock.",
    category: .windows,
    tags: [.windowsSwitcher],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.minimizeAll(keepingFocused: false)
  }
}

/// `WIN-04` — Minimise every window except the one in front.
@MainActor
public final class MinimizeAllExceptFrontmost: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-04",
    title: "Minimize all but the frontmost window",
    blurb: "Clears the screen apart from what you are working in.",
    category: .windows,
    tags: [.highlight, .windowsSwitcher],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.minimizeAll(keepingFocused: true)
  }
}

/// `WIN-05` — Minimise the active app's other windows.
@MainActor
public final class MinimizeOtherWindowsOfApp: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-05",
    title: "Minimize the app's other windows",
    blurb: "Leaves only the window you are using, within the current app.",
    category: .windows,
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.requireAccessibility()

    guard let app = NSWorkspace.shared.frontmostApplication else {
      return
    }
    let focused = AXAccess.focusedWindow()
    let others = AXAccess.windows(ofPID: app.processIdentifier, includingMinimized: false)
      .filter { !WindowActionSupport.isSame($0, focused) }
    for window in others {
      window.setMinimized(true)
    }
  }
}

/// `WIN-06` — Bring every minimised window back.
@MainActor
public final class UnminimizeAllWindows: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-06",
    title: "Unminimize all windows",
    blurb: "Restores everything currently sitting in the Dock.",
    category: .windows,
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.requireAccessibility()

    for window in AXAccess.allWindows() where window.isMinimized {
      window.setMinimized(false)
    }
  }
}

/// `WIN-01` — Hide every app, leaving an empty desktop.
@MainActor
public final class HideAllWindows: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-01",
    title: "Hide all windows",
    blurb: "Hides every app at once, leaving the desktop clear.",
    category: .windows,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    // Hiding rather than minimising: it is one step to undo, and it does not fill the
    // Dock with every window that was open.
    for app in NSWorkspace.shared.runningApplications {
      // Hiding ourselves would close the menu the action was invoked from.
      guard app.activationPolicy == .regular,
            !app.isHidden,
            app.bundleIdentifier != Bundle.main.bundleIdentifier
      else {
        continue
      }
      app.hide()
    }
  }
}

/// `WIN-02` — Leave only the current window on screen.
@MainActor
public final class IsolateWindow: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "WIN-02",
    title: "Isolate the current window",
    blurb: "Hides every other app and minimizes this app's other windows.",
    category: .windows,
    tags: [.highlight],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.requireAccessibility()

    guard let front = NSWorkspace.shared.frontmostApplication else {
      return
    }

    // Other apps are hidden rather than minimised so restoring is one step.
    for app in NSWorkspace.shared.runningApplications {
      guard app.activationPolicy == .regular,
            app.processIdentifier != front.processIdentifier,
            app.bundleIdentifier != Bundle.main.bundleIdentifier
      else {
        continue
      }
      app.hide()
    }

    let focused = AXAccess.focusedWindow()
    let others = AXAccess.windows(ofPID: front.processIdentifier, includingMinimized: false)
      .filter { !WindowActionSupport.isSame($0, focused) }
    for window in others {
      window.setMinimized(true)
    }
  }
}

/// `DOCK-06` — Fill the screen instead of entering fullscreen.
@MainActor
public final class FillWindowToScreen: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "DOCK-06",
    title: "Fill the window to the screen",
    blurb: "Resizes the current window to fill the screen without going fullscreen.",
    category: .dock,
    tags: [.windowsSwitcher],
    permissions: [.accessibility]
  )

  public init() {}

  public func perform() async throws {
    try WindowActionSupport.requireAccessibility()

    guard let window = AXAccess.focusedWindow() else {
      throw FeatureError.failed(reason: "There is no window in front to fill.")
    }
    // The zoom button fills rather than entering fullscreen, which is the behaviour
    // this feature exists to make the default.
    guard window.press(.zoom) else {
      throw FeatureError.failed(reason: "This window cannot be resized.")
    }
  }
}

/// `DOCK-07` — Hide the app instead of minimising its window.
@MainActor
public final class HideAppInsteadOfMinimizing: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "DOCK-07",
    title: "Hide the app instead of minimizing",
    blurb: "Hides the whole app rather than sending one window to the Dock.",
    category: .dock
  )

  public init() {}

  public func perform() async throws {
    guard let app = NSWorkspace.shared.frontmostApplication,
          app.bundleIdentifier != Bundle.main.bundleIdentifier
    else {
      return
    }
    app.hide()
  }
}

/// `DOCK-05` — Restore an app's minimised windows when it is activated.
@MainActor
public final class UnminimizeOnActivate: Tweak {
  public static let metadata = FeatureMetadata(
    id: "DOCK-05",
    title: "Restore windows when an app is activated",
    blurb: "Brings an app's minimized windows back when you switch to it.",
    category: .dock,
    tags: [.windowsSwitcher],
    permissions: [.accessibility]
  )

  private var observer: NSObjectProtocol?

  public init() {}

  public func activate() throws {
    guard observer == nil else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }

    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { notification in
      let key = NSWorkspace.applicationUserInfoKey
      guard let app = notification.userInfo?[key] as? NSRunningApplication,
            app.activationPolicy == .regular
      else {
        return
      }
      MainActor.assumeIsolated { Self.restoreWindows(ofPID: app.processIdentifier) }
    }
  }

  public func deactivate() {
    if let observer {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    observer = nil
  }

  static func restoreWindows(ofPID pid: pid_t) {
    for window in AXAccess.windows(ofPID: pid) where window.isMinimized {
      window.setMinimized(false)
    }
  }
}
