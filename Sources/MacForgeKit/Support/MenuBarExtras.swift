import AppKit
import ApplicationServices
import Foundation

/// One of the system's own menu bar items.
///
/// Two kinds exist and they are found differently. Control Centre's items publish an
/// accessibility identifier; the ones supplied by an app of their own — Passwords and
/// Weather each ship a hidden login item for theirs — publish nothing at all, so the
/// owning process is what identifies them.
public struct SystemMenuBarExtra: Sendable {
  /// The accessibility identifier, for the items that have one.
  public let identifier: String?

  /// The bundle identifier of the process that owns it, for the items that do not.
  public let ownerBundleID: String?

  /// Where the user switches the item on, named in the error when it is absent.
  public let whereToEnable: String

  public init(identifier: String? = nil, ownerBundleID: String? = nil, whereToEnable: String) {
    self.identifier = identifier
    self.ownerBundleID = ownerBundleID
    self.whereToEnable = whereToEnable
  }
}

public extension SystemMenuBarExtra {
  static let passwords = SystemMenuBarExtra(
    ownerBundleID: "com.apple.Passwords.MenuBarExtra",
    whereToEnable: "Passwords ▸ Settings ▸ Show Passwords in Menu Bar"
  )

  static let weather = SystemMenuBarExtra(
    ownerBundleID: "com.apple.weather.menu",
    whereToEnable: "Weather ▸ Settings ▸ Show Weather in Menu Bar"
  )

  static let nowPlaying = SystemMenuBarExtra(
    identifier: "com.apple.menuextra.now-playing",
    whereToEnable: "System Settings ▸ Control Centre ▸ Now Playing"
  )
}

/// Opening the system's menu bar items from the keyboard.
///
/// macOS gives most menu bar items no keyboard shortcut of their own, but every one of
/// them answers to the Accessibility press action, which opens exactly the window a
/// click would.
@MainActor
public enum MenuBarExtras {
  /// Opens a menu bar item's window.
  ///
  /// - Throws: ``FeatureError/unsupported(reason:)`` when the item is not in the menu
  ///   bar, naming the setting that puts it there.
  public static func press(_ extra: SystemMenuBarExtra) throws {
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    guard let element = find(extra) else {
      throw FeatureError.unsupported(
        reason: "that item is not in the menu bar. Turn it on in \(extra.whereToEnable)"
      )
    }
    guard AXUIElementPerformAction(element, kAXPressAction as CFString) == .success else {
      throw FeatureError.failed(reason: "macOS refused to open that menu bar item.")
    }
  }

  static func find(_ extra: SystemMenuBarExtra) -> AXUIElement? {
    for app in NSWorkspace.shared.runningApplications {
      if let wanted = extra.ownerBundleID, app.bundleIdentifier != wanted {
        continue
      }
      for element in items(of: app) {
        guard let wanted = extra.identifier else {
          return element
        }
        if AXAccess.string(element, "AXIdentifier") == wanted {
          return element
        }
      }
    }
    return nil
  }

  /// The menu bar items one process owns.
  ///
  /// Menu bar items hang off a menu bar of their own rather than the app's, which is
  /// why the extras bar is asked for first.
  static func items(of app: NSRunningApplication) -> [AXUIElement] {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard let bar = AXAccess.value(element, "AXExtrasMenuBar")
      ?? AXAccess.value(element, kAXMenuBarAttribute),
      let children = AXAccess.value(
        unsafeDowncast(bar, to: AXUIElement.self),
        kAXChildrenAttribute
      ) as? [AXUIElement]
    else {
      return []
    }
    return children.filter {
      AXAccess.string($0, kAXSubroleAttribute) == "AXMenuExtra"
    }
  }
}
