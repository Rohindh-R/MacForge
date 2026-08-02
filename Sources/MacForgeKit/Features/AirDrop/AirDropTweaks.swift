import AppKit
import Darwin
import Foundation

/// Recognising files that arrived over AirDrop.
public enum AirDropOrigin {
  static let quarantineAttribute = "com.apple.quarantine"

  /// The agent name macOS records for an AirDrop transfer.
  static let agent = "AirDrop"

  /// Whether a file arrived over AirDrop.
  ///
  /// macOS records the receiving agent in the quarantine attribute, which is the only
  /// durable marker distinguishing an AirDrop from a browser download once both are
  /// sitting in Downloads.
  public static func isFromAirDrop(_ url: URL) -> Bool {
    quarantineValue(of: url).map { containsAgent($0) } ?? false
  }

  /// Whether a quarantine string names AirDrop as the agent.
  ///
  /// The value is semicolon-separated: flags, timestamp, agent, and an identifier.
  /// Matching the agent field specifically avoids a false positive on a file whose
  /// download URL merely mentions AirDrop.
  static func containsAgent(_ quarantine: String) -> Bool {
    let fields = quarantine.split(separator: ";", omittingEmptySubsequences: false)
    guard fields.count >= 3 else {
      return false
    }
    return fields[2].localizedCaseInsensitiveContains(agent)
  }

  static func quarantineValue(of url: URL) -> String? {
    let size = getxattr(url.path, quarantineAttribute, nil, 0, 0, XATTR_NOFOLLOW)
    guard size > 0 else {
      return nil
    }
    var buffer = [UInt8](repeating: 0, count: size)
    guard getxattr(url.path, quarantineAttribute, &buffer, size, 0, XATTR_NOFOLLOW) == size else {
      return nil
    }
    return String(bytes: buffer, encoding: .utf8)
  }
}

/// `AIR-02` — File AirDrop arrivals into a folder of their own.
///
/// AirDrop drops everything into Downloads alongside browser downloads, which is where
/// received files get lost.
@MainActor
public final class FileAirDropArrivals: Tweak {
  static let folderOption = "folder"

  public static let metadata = FeatureMetadata(
    id: "AIR-02",
    title: "File AirDrop arrivals separately",
    blurb: "Moves files received over AirDrop into their own folder instead of Downloads.",
    category: .airDrop,
    options: [
      FeatureOption(id: folderOption, title: "Move to", kind: .folder(default: nil))
    ]
  )

  private var watcher: FolderWatcher?

  public init() {}

  /// Where arrivals are filed, defaulting to an AirDrop folder inside Downloads.
  var destination: URL? {
    if let chosen = options.url(Self.folderOption) {
      return chosen
    }
    return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?
      .appendingPathComponent("AirDrop", isDirectory: true)
  }

  public func activate() throws {
    guard watcher == nil else {
      return
    }
    guard let downloads = FileManager.default
      .urls(for: .downloadsDirectory, in: .userDomainMask).first
    else {
      throw FeatureError.unsupported(reason: "there is no Downloads folder")
    }

    let watcher = FolderWatcher(folder: downloads) { [weak self] urls in
      self?.fileArrivals(urls)
    }
    try watcher.start()
    self.watcher = watcher
  }

  public func deactivate() {
    watcher?.stop()
    watcher = nil
  }

  private func fileArrivals(_ urls: [URL]) {
    guard let destination else {
      return
    }

    for url in urls {
      // A file still being written has no final quarantine value yet, and moving it
      // mid-transfer would corrupt it.
      guard FolderWatcher.isComplete(url), AirDropOrigin.isFromAirDrop(url) else {
        continue
      }
      _ = try? FolderHousekeeping.move(
        url,
        to: destination.appendingPathComponent(url.lastPathComponent)
      )
    }
  }
}

/// The process that presents the AirDrop sheet.
///
/// A file-scope constant rather than a static member so the notification closure,
/// which is Sendable, can read it without hopping to the main actor first.
private let sharingUIBundleID = "com.apple.sharingui"

/// `AIR-01` — Pick the AirDrop recipient without clicking.
///
/// The share sheet offers no API, so the button is found and pressed through the
/// Accessibility API. Only useful when there is exactly one nearby device — with
/// several, choosing for the user would send the file to the wrong person.
@MainActor
public final class AutoSelectAirDropTarget: Tweak {
  public static let metadata = FeatureMetadata(
    id: "AIR-01",
    title: "Select the AirDrop target automatically",
    blurb: "Picks the recipient when exactly one device is nearby.",
    category: .airDrop,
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
            app.bundleIdentifier == sharingUIBundleID
      else {
        return
      }
      MainActor.assumeIsolated {
        // The sheet needs a moment to populate before its buttons exist.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
          MainActor.assumeIsolated { Self.selectSoleRecipient(pid: app.processIdentifier) }
        }
      }
    }
  }

  public func deactivate() {
    if let observer {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    observer = nil
  }

  /// Presses the only recipient button, if there is exactly one.
  static func selectSoleRecipient(pid: pid_t) {
    let app = AXUIElementCreateApplication(pid)
    let buttons = recipientButtons(in: app)

    // Choosing among several would send the file to the wrong person.
    guard buttons.count == 1, let button = buttons.first else {
      return
    }
    AXUIElementPerformAction(button, kAXPressAction as CFString)
  }

  /// Buttons in the sheet that look like recipients.
  static func recipientButtons(in element: AXUIElement, depth: Int = 0) -> [AXUIElement] {
    guard depth < 6 else {
      return []
    }
    guard let children = AXAccess.value(element, kAXChildrenAttribute) as? [AXUIElement] else {
      return []
    }

    var found: [AXUIElement] = []
    for child in children {
      if isRecipientButton(child) {
        found.append(child)
      }
      found.append(contentsOf: recipientButtons(in: child, depth: depth + 1))
    }
    return found
  }

  /// Whether an element is a recipient rather than one of the sheet's own controls.
  static func isRecipientButton(_ element: AXUIElement) -> Bool {
    guard AXAccess.string(element, kAXRoleAttribute) == kAXButtonRole as String,
          let title = AXAccess.string(element, kAXTitleAttribute),
          !title.isEmpty
    else {
      return false
    }
    return !controlTitles.contains(title)
  }

  /// Buttons that are part of the sheet's own controls rather than recipients.
  static let controlTitles: Set<String> = ["Cancel", "Done", "Close", "OK"]
}

/// `UTIL-24` — Run Maps in a different language from the rest of the system.
@MainActor
public final class OverrideMapsLanguage: Tweak {
  static let languageOption = "language"

  public static let metadata = FeatureMetadata(
    id: "UTIL-24",
    title: "Override the Maps language",
    blurb: "Shows Maps in a language of its own, useful for local place names abroad.",
    category: .utilities,
    options: [
      FeatureOption(
        id: languageOption,
        title: "Language",
        kind: .number(default: 0, range: 0 ... 5)
      )
    ]
  )

  /// Offered languages, as BCP 47 codes.
  static let languages = ["en", "fr", "de", "es", "ja", "hi"]

  private static let domain = SystemDefaults.Domain("com.apple.Maps")
  private static let key = "AppleLanguages"

  public init() {}

  var language: String {
    let index = min(
      max(options.integer(Self.languageOption, default: 0), 0),
      Self.languages.count - 1
    )
    return Self.languages[index]
  }

  public func activate() throws {
    // The value is an array, which PriorValue cannot record, so a user who already
    // set one is left alone rather than having it overwritten irrecoverably.
    //
    // Asked of Maps' own domain rather than what Maps resolves to: every Mac inherits
    // AppleLanguages from the system, so the resolving read finds one on every machine
    // and this feature would refuse to run for everybody.
    guard SystemDefaults.ownArray(Self.key, in: Self.domain) == nil else {
      throw FeatureError.failed(
        reason: "Maps already has a language override that MacForge cannot restore."
      )
    }
    try SystemDefaults.setArray([language], key: Self.key, in: Self.domain)
  }

  public func deactivate() {
    // Removing restores the system language, which is where an unset key leaves it.
    try? SystemDefaults.remove(key: Self.key, in: Self.domain)
  }
}
