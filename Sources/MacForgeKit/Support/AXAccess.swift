import AppKit
import ApplicationServices
import Foundation

/// A window belonging to another application, reached through the Accessibility API.
@MainActor
public struct AXWindow {
  let element: AXUIElement

  /// The owning application's process identifier.
  public let ownerPID: pid_t

  public var title: String {
    AXAccess.string(element, kAXTitleAttribute) ?? ""
  }

  public var isMinimized: Bool {
    AXAccess.bool(element, kAXMinimizedAttribute) ?? false
  }

  /// Where the window sits on screen, in top-left screen coordinates.
  public var frame: CGRect {
    AXAccess.frame(element)
  }

  /// The window's Accessibility subrole, or an empty string when it reports none.
  public var subrole: String {
    AXAccess.string(element, kAXSubroleAttribute) ?? ""
  }

  /// Whether this is a real window rather than a panel, sheet, or drawer.
  ///
  /// Minimising a sheet or a popover either fails or leaves the owning app in a broken
  /// state, so only standard windows are ever acted on.
  public var isStandard: Bool {
    subrole == kAXStandardWindowSubrole as String
  }

  public func setMinimized(_ minimized: Bool) {
    AXAccess.set(element, kAXMinimizedAttribute, minimized as CFBoolean)
  }

  /// Presses one of the window's title bar buttons.
  public func press(_ button: TitleBarButton) -> Bool {
    guard let value = AXAccess.value(element, button.attribute) else {
      return false
    }
    // The attribute is only present when the button exists; a window with no zoom
    // button simply reports nothing rather than erroring.
    let child = value as! AXUIElement // swiftlint:disable:this force_cast
    return AXUIElementPerformAction(child, kAXPressAction as CFString) == .success
  }

  public enum TitleBarButton {
    case close
    case minimize
    case zoom

    var attribute: String {
      switch self {
      case .close: kAXCloseButtonAttribute
      case .minimize: kAXMinimizeButtonAttribute
      case .zoom: kAXZoomButtonAttribute
      }
    }
  }
}

/// Reading and driving other applications through the Accessibility API.
///
/// Named `AXAccess` rather than `Accessibility` because the latter is a system
/// module name and shadowing it makes the module graph circular.
///
/// Every call needs Accessibility permission. Without it the API returns an error
/// rather than prompting, so features that use this declare the permission and the
/// coordinator gates them before they ever run.
@MainActor
public enum AXAccess {
  /// Whether MacForge currently has permission.
  public static var isTrusted: Bool {
    AXIsProcessTrusted()
  }

  /// Asks macOS to show the permission prompt.
  public static func requestPermission() {
    // The key constant is a global var and therefore not concurrency-safe to read
    // directly; its value is a documented, stable string.
    let options = ["AXTrustedCheckOptionPrompt": true]
    _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
  }

  /// Every standard window of every ordinary running application.
  ///
  /// Agents and daemons are skipped: they have no windows a user would recognise, and
  /// asking them costs a round trip each.
  public static func allWindows(includingMinimized: Bool = true) -> [AXWindow] {
    NSWorkspace.shared.runningApplications
      .filter { $0.activationPolicy == .regular }
      .flatMap { windows(ofPID: $0.processIdentifier, includingMinimized: includingMinimized) }
  }

  /// The windows of one application.
  public static func windows(
    ofPID pid: pid_t,
    includingMinimized: Bool = true
  ) -> [AXWindow] {
    rawWindows(ofPID: pid)
      .filter(\.isStandard)
      .filter { includingMinimized || !$0.isMinimized }
  }

  /// One application's windows, before any filtering by subrole.
  static func rawWindows(ofPID pid: pid_t) -> [AXWindow] {
    let app = AXUIElementCreateApplication(pid)

    guard let value = value(app, kAXWindowsAttribute),
          let elements = value as? [AXUIElement]
    else {
      return []
    }
    return elements.map { AXWindow(element: $0, ownerPID: pid) }
  }

  /// Every window a person would recognise as one, from every running process.
  ///
  /// Broader than ``allWindows(includingMinimized:)`` in two ways that matching against
  /// Mission Control needs. Menu bar apps are included, because their settings windows
  /// get a tile like anyone else's. And `AXDialog` counts, because some cross-platform
  /// toolkits report it for their main window. Widgets and wallpaper helpers report
  /// `AXUnknown` and stay out, as does the Finder's desktop, which reports no subrole
  /// and is never something to close or quit.
  public static func everyVisibleWindow() -> [AXWindow] {
    let recognised: Set<String> = [
      kAXStandardWindowSubrole as String,
      kAXDialogSubrole as String
    ]
    return NSWorkspace.shared.runningApplications
      .flatMap { rawWindows(ofPID: $0.processIdentifier) }
      .filter { recognised.contains($0.subrole) && !$0.isMinimized }
  }

  /// The frontmost application's windows.
  public static func frontmostWindows() -> [AXWindow] {
    guard let app = NSWorkspace.shared.frontmostApplication else {
      return []
    }
    return windows(ofPID: app.processIdentifier)
  }

  /// The window the user is actually working in.
  public static func focusedWindow() -> AXWindow? {
    guard let app = NSWorkspace.shared.frontmostApplication else {
      return nil
    }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard let value = value(element, kAXFocusedWindowAttribute) else {
      return nil
    }
    // swiftlint:disable:next force_cast
    return AXWindow(element: value as! AXUIElement, ownerPID: app.processIdentifier)
  }

  /// Whether the focused element accepts typing.
  ///
  /// Used by the key remaps: a Delete inside a text field must still delete text
  /// rather than being repurposed for navigation.
  public static func focusedElementIsEditable() -> Bool {
    guard let app = NSWorkspace.shared.frontmostApplication else {
      return false
    }
    let element = AXUIElementCreateApplication(app.processIdentifier)
    guard let focused = value(element, kAXFocusedUIElementAttribute) else {
      return false
    }
    // swiftlint:disable:next force_cast
    let target = focused as! AXUIElement

    let role = string(target, kAXRoleAttribute)
    let isTextRole = role == kAXTextFieldRole as String || role == kAXTextAreaRole as String
    if isTextRole {
      return true
    }
    // Web content reports a generic role, so settability of the value is the reliable
    // signal for a contenteditable field or a form input.
    var settable = DarwinBoolean(false)
    let status = AXUIElementIsAttributeSettable(
      target,
      kAXValueAttribute as CFString,
      &settable
    )
    return status == .success && settable.boolValue
  }

  /// Brings a window to the front of its application.
  public static func raise(_ window: AXWindow) {
    AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
    NSRunningApplication(processIdentifier: window.ownerPID)?.activate()
  }

  // MARK: - Attribute plumbing

  static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else {
      return nil
    }
    return result
  }

  static func string(_ element: AXUIElement, _ attribute: String) -> String? {
    value(element, attribute) as? String
  }

  static func bool(_ element: AXUIElement, _ attribute: String) -> Bool? {
    value(element, attribute) as? Bool
  }

  /// An element's position and size as one rectangle, in top-left screen coordinates.
  ///
  /// Both arrive as opaque `AXValue`s and are of no use apart, so they are read
  /// together. An element that reports neither yields an empty rectangle, which no hit
  /// test matches.
  static func frame(_ element: AXUIElement) -> CGRect {
    var origin = CGPoint.zero
    var size = CGSize.zero
    if let raw = value(element, kAXPositionAttribute) {
      AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cgPoint, &origin)
    }
    if let raw = value(element, kAXSizeAttribute) {
      AXValueGetValue(unsafeDowncast(raw, to: AXValue.self), .cgSize, &size)
    }
    return CGRect(origin: origin, size: size)
  }

  @discardableResult
  static func set(_ element: AXUIElement, _ attribute: String, _ value: CFTypeRef) -> Bool {
    AXUIElementSetAttributeValue(element, attribute as CFString, value) == .success
  }
}
