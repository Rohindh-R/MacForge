import AppKit
import Foundation

/// One of macOS's own keyboard shortcuts.
public struct SystemShortcut: Equatable, Sendable {
  public let identifier: Int
  public let name: String
  public let isEnabled: Bool
  public let keyCode: Int?
  public let modifiers: Int?

  /// The shortcut written the way a menu would show it.
  public var displayString: String {
    guard let keyCode, let modifiers else {
      return "unassigned"
    }
    return SystemShortcuts.describe(keyCode: keyCode, modifiers: modifiers)
  }
}

/// Reading the system's own shortcut assignments.
///
/// macOS keeps them in `com.apple.symbolichotkeys` keyed by a numeric identifier. The
/// identifiers are undocumented, so only the ones that are stable and worth naming are
/// mapped; the rest are reported by number rather than hidden.
public enum SystemShortcuts {
  static let domain = "com.apple.symbolichotkeys"
  static let key = "AppleSymbolicHotKeys"

  /// Identifiers whose meaning is well established.
  static let names: [Int: String] = [
    7: "Move focus to the menu bar",
    8: "Move focus to the Dock",
    27: "Move focus to the window drawer",
    32: "Mission Control",
    33: "Application windows",
    36: "Show Desktop",
    37: "Show Dashboard",
    52: "Turn zoom on or off",
    57: "Turn VoiceOver on or off",
    59: "Move focus to the next window",
    60: "Select the previous input source",
    61: "Select the next input source",
    64: "Show Spotlight search",
    65: "Show Finder search window",
    79: "Move left a Space",
    81: "Move right a Space",
    98: "Show Help menu",
    118: "Switch to Desktop 1",
    160: "Show Launchpad",
    162: "Show Notification Centre",
    175: "Show Quick Note"
  ]

  /// Every shortcut macOS has recorded, sorted by identifier.
  public static func all() -> [SystemShortcut] {
    guard let defaults = UserDefaults(suiteName: domain),
          let raw = defaults.dictionary(forKey: key)
    else {
      return []
    }

    return raw.compactMap { entry -> SystemShortcut? in
      guard let identifier = Int(entry.key), let body = entry.value as? [String: Any] else {
        return nil
      }
      let enabled = body["enabled"] as? Bool ?? false
      let parameters = (body["value"] as? [String: Any])?["parameters"] as? [Any]

      // parameters is [character, keyCode, modifiers]; a shortcut with no binding
      // stores a shorter array rather than nulls.
      let keyCode = parameters?.count ?? 0 > 1 ? parameters?[1] as? Int : nil
      let modifiers = parameters?.count ?? 0 > 2 ? parameters?[2] as? Int : nil

      return SystemShortcut(
        identifier: identifier,
        name: names[identifier] ?? "System shortcut \(identifier)",
        isEnabled: enabled,
        keyCode: keyCode,
        modifiers: modifiers
      )
    }
    .sorted { $0.identifier < $1.identifier }
  }

  /// Which system shortcut, if any, owns a key combination.
  public static func owner(ofKeyCode keyCode: Int, modifiers: Int) -> SystemShortcut? {
    all().first { $0.isEnabled && $0.keyCode == keyCode && $0.modifiers == modifiers }
  }

  /// Renders a key code and modifier mask the way a menu would.
  public static func describe(keyCode: Int, modifiers: Int) -> String {
    var text = ""
    // The order matches how macOS itself renders modifiers.
    if modifiers & 0x40000 != 0 {
      text += "⌃"
    }
    if modifiers & 0x80000 != 0 {
      text += "⌥"
    }
    if modifiers & 0x20000 != 0 {
      text += "⇧"
    }
    if modifiers & 0x100000 != 0 {
      text += "⌘"
    }
    return text + keyName(keyCode)
  }

  static func keyName(_ keyCode: Int) -> String {
    let named: [Int: String] = [
      36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋",
      123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
    if let name = named[keyCode] {
      return name
    }
    let letters: [Int: String] = [
      0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
      11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U",
      34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M"
    ]
    return letters[keyCode] ?? "key \(keyCode)"
  }
}

/// `KEY-03` — Show which system shortcut owns a key combination.
///
/// Answers the question that comes up when a shortcut mysteriously does nothing: what
/// already has it.
@MainActor
public final class KeyboardShortcutInspector: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "KEY-03",
    title: "Inspect system keyboard shortcuts",
    blurb: "Lists what macOS has bound, so you can find what is stealing a shortcut.",
    category: .keyboard,
    tags: [.fragile]
  )

  public init() {}

  public func perform() async throws {
    let shortcuts = SystemShortcuts.all().filter(\.isEnabled)
    guard !shortcuts.isEmpty else {
      throw FeatureError.failed(reason: "macOS reports no assigned system shortcuts.")
    }

    let text = shortcuts
      .map { "\($0.displayString)\t\($0.name)" }
      .joined(separator: "\n")

    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)

    let alert = NSAlert()
    alert.messageText = "\(shortcuts.count) system shortcuts"
    alert.informativeText = "The full list has been copied to the clipboard.\n\n"
      + shortcuts.prefix(12).map { "\($0.displayString)  \($0.name)" }.joined(separator: "\n")
    alert.runModal()
  }
}

/// `UTIL-23` — Change the default browser without the confirmation dialog.
@MainActor
public final class SetDefaultBrowser: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-23",
    title: "Change the default browser",
    blurb: "Switches the default browser directly, skipping the confirmation dialog.",
    category: .utilities,
    tags: [.fragile]
  )

  public init() {}

  private static let probeURL = URL(string: "https://example.com")!

  /// The bundle identifier currently handling web links.
  ///
  /// Read through NSWorkspace, which has a supported API for this. Only the *setter*
  /// needs the older call, because the modern one shows the confirmation dialog this
  /// feature exists to skip.
  public static func currentBrowser() -> String? {
    guard let url = NSWorkspace.shared.urlForApplication(toOpen: probeURL) else {
      return nil
    }
    return Bundle(url: url)?.bundleIdentifier
  }

  /// Browsers installed on this Mac.
  public static func availableBrowsers() -> [(name: String, bundleID: String)] {
    NSWorkspace.shared.urlsForApplications(toOpen: probeURL)
      .compactMap { url in
        guard let identifier = Bundle(url: url)?.bundleIdentifier else {
          return nil
        }
        return (url.deletingPathExtension().lastPathComponent, identifier)
      }
      .sorted { $0.name < $1.name }
  }

  public func perform() async throws {
    let browsers = Self.availableBrowsers()
    guard browsers.count > 1 else {
      throw FeatureError.unsupported(reason: "only one browser is installed")
    }

    guard let chosen = Self.choose(from: browsers) else {
      return
    }

    // Both schemes, or links would split between two browsers.
    //
    // Called through dlsym: NSWorkspace's modern equivalent presents a confirmation
    // dialog, which is precisely what this feature exists to avoid, so the older
    // Launch Services call is the only one that does the job.
    typealias SetHandler = @convention(c) (CFString, CFString) -> OSStatus
    guard let handle = dlopen(nil, RTLD_LAZY),
          let symbol = dlsym(handle, "LSSetDefaultHandlerForURLScheme")
    else {
      throw FeatureError.unsupported(reason: "this macOS version does not allow it directly")
    }
    let setHandler = unsafeBitCast(symbol, to: SetHandler.self)
    for scheme in ["http", "https"] {
      _ = setHandler(scheme as CFString, chosen as CFString)
    }
  }

  private static func choose(from browsers: [(name: String, bundleID: String)]) -> String? {
    let current = currentBrowser()
    let alert = NSAlert()
    alert.messageText = "Default Browser"
    alert.informativeText = "Links will open in the browser you choose."

    let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 25))
    popup.addItems(withTitles: browsers.map(\.name))
    if let index = browsers.firstIndex(where: { $0.bundleID == current }) {
      popup.selectItem(at: index)
    }
    alert.accessoryView = popup
    alert.addButton(withTitle: "Set")
    alert.addButton(withTitle: "Cancel")

    guard alert.runModal() == .alertFirstButtonReturn else {
      return nil
    }
    return browsers[popup.indexOfSelectedItem].bundleID
  }
}
