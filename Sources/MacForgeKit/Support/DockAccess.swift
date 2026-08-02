import AppKit
import ApplicationServices
import Foundation

/// One item in the Dock.
public struct DockItem: Equatable, Sendable {
  public let title: String
  public let subrole: String
  public let frame: CGRect
  public let isRunning: Bool

  /// Whether this is an app rather than a folder, spacer, or the Trash.
  public var isApplication: Bool {
    subrole == "AXApplicationDockItem"
  }

  /// Whether this is a folder or stack.
  public var isFolder: Bool {
    subrole == "AXFolderDockItem"
  }

  /// Whether this is one of the blank gaps.
  public var isSpacer: Bool {
    subrole == "AXSpacerDockItem" || subrole == "AXSmallSpacerDockItem"
  }
}

/// Reading the Dock through the Accessibility API.
///
/// The Dock exposes no API of its own, but it does publish its items as accessibility
/// elements complete with positions — which is enough to work out what a click landed
/// on without guessing from coordinates alone.
@MainActor
public enum DockAccess {
  /// Every item currently in the Dock, in order.
  public static func items() -> [DockItem] {
    guard let element = dockItemList() else {
      return []
    }
    guard let children = AXAccess.value(element, kAXChildrenAttribute) as? [AXUIElement] else {
      return []
    }
    return children.compactMap(describe)
  }

  /// The item at a screen point, if any.
  ///
  /// - Parameter location: A point in event coordinates, which share the Dock's
  ///   top-left origin, so no flipping is needed.
  public static func item(at location: CGPoint) -> DockItem? {
    items().first { $0.frame.contains(location) }
  }

  /// The raw element at a point, for pressing.
  static func element(at location: CGPoint) -> AXUIElement? {
    guard let list = dockItemList(),
          let children = AXAccess.value(list, kAXChildrenAttribute) as? [AXUIElement]
    else {
      return nil
    }
    return children.first { child in
      guard let item = describe(child) else { return false }
      return item.frame.contains(location)
    }
  }

  /// Performs a named accessibility action on the Dock item at a point.
  ///
  /// The Dock publishes actions such as `AXShowMenu`, which is far more reliable than
  /// synthesising a right-click at the same coordinates.
  @discardableResult
  public static func perform(_ action: String, atLocation location: CGPoint) -> Bool {
    guard let element = element(at: location) else {
      return false
    }
    return AXUIElementPerformAction(element, action as CFString) == .success
  }

  private static func dockItemList() -> AXUIElement? {
    guard let dock = NSWorkspace.shared.runningApplications
      .first(where: { $0.bundleIdentifier == "com.apple.dock" })
    else {
      return nil
    }
    let application = AXUIElementCreateApplication(dock.processIdentifier)
    guard let children = AXAccess.value(application, kAXChildrenAttribute) as? [AXUIElement]
    else {
      return nil
    }
    // The Dock has several children; the item strip is the list.
    return children.first {
      AXAccess.string($0, kAXRoleAttribute) == kAXListRole as String
    }
  }

  private static func describe(_ element: AXUIElement) -> DockItem? {
    guard let subrole = AXAccess.string(element, kAXSubroleAttribute) else {
      return nil
    }

    return DockItem(
      title: AXAccess.string(element, kAXTitleAttribute) ?? "",
      subrole: subrole,
      frame: AXAccess.frame(element),
      isRunning: AXAccess.bool(element, "AXIsApplicationRunning") ?? false
    )
  }

  /// The running application matching a Dock item.
  ///
  /// Matched on localised name, which is what the Dock publishes; there is no bundle
  /// identifier on the element.
  public static func runningApplication(for item: DockItem) -> NSRunningApplication? {
    NSWorkspace.shared.runningApplications.first {
      $0.activationPolicy == .regular && $0.localizedName == item.title
    }
  }
}
