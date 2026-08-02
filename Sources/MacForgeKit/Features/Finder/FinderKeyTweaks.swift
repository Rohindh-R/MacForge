import AppKit
import Foundation

/// The clipboard of files waiting to be moved by ``FinderCutAndPaste``.
///
/// A cut is only a marker: nothing moves until the paste, so cutting and then changing
/// your mind loses nothing. macOS itself has no cut-for-files concept, which is why
/// this state has to live here.
@MainActor
public enum FinderCutClipboard {
  private(set) static var pending: [URL] = []

  /// Marks files for moving, replacing anything previously marked.
  public static func markForMove(_ urls: [URL]) {
    pending = urls
  }

  public static func clear() {
    pending = []
  }

  public static var hasPendingMove: Bool {
    !pending.isEmpty
  }
}

/// Base for the tweaks that remap a key inside one app.
///
/// Each subclass says which app it applies to and what to do; registration with the
/// shared tap and the frontmost-app check happen here.
@MainActor
public class AppKeyTweak {
  /// Bundle identifier this applies to.
  public var targetBundleID: String {
    ""
  }

  /// Events this tweak wants to see.
  public var eventMask: CGEventMask {
    .keyDown
  }

  private var registered = false

  public required init() {}

  /// Decides about one event. Subclasses override.
  public func handle(_ event: TappedEvent) -> EventDisposition {
    .pass
  }

  public func startTapping(id: String) throws {
    guard !registered else {
      return
    }
    let target = targetBundleID
    try EventTapService.shared.register(id: id, mask: eventMask) { [weak self] event in
      // Cheapest possible rejection first: most keystrokes are not in the target app.
      guard event.frontmostBundleID == target else {
        return .pass
      }
      return self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func stopTapping(id: String) {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: id)
    registered = false
  }
}

/// Runs AppleScript against Finder for the remapped keys.
@MainActor
public enum FinderScripting {
  /// Paths currently selected in Finder.
  public static func selection() -> [URL] {
    let source = """
    tell application "Finder"
      set output to ""
      repeat with anItem in (get selection)
        set output to output & POSIX path of (anItem as alias) & linefeed
      end repeat
      return output
    end tell
    """
    guard let text = (try? AppleScriptRunner.string(source)) else {
      return []
    }
    return text
      .split(separator: "\n")
      .map { URL(fileURLWithPath: String($0)) }
  }

  /// The folder the front Finder window is showing.
  public static func currentFolder() -> URL? {
    let source = """
    tell application "Finder"
      if (count of windows) is 0 then return ""
      return POSIX path of (target of front window as alias)
    end tell
    """
    guard let path = (try? AppleScriptRunner.string(source)), !path.isEmpty else {
      return nil
    }
    return URL(fileURLWithPath: path)
  }

  static func run(_ source: String) {
    try? AppleScriptRunner.run(source)
  }
}

/// `FIND-01` — Move files with Command-X then Command-V.
///
/// More logical than copy-then-move, and it matches the muscle memory of anyone who
/// also uses Windows or Linux.
@MainActor
public final class FinderCutAndPaste: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-01",
    title: "Move files with cut and paste",
    blurb: "⌘X marks files to move, ⌘V moves them. Nothing moves until you paste.",
    category: .finder,
    tags: [.highlight, .windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  override public var targetBundleID: String {
    "com.apple.finder"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    FinderCutClipboard.clear()
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.hasExactly(.maskCommand) else {
      return .pass
    }

    switch event.keyCode {
    case KeyCode.letterX:
      let selection = FinderScripting.selection()
      guard !selection.isEmpty else {
        return .pass
      }
      FinderCutClipboard.markForMove(selection)
      // Also put them on the real clipboard, so Command-V in another app still works
      // and so the cut is visible to anything else that reads file URLs.
      NSPasteboard.general.clearContents()
      NSPasteboard.general.writeObjects(selection as [NSURL])
      return .swallow

    case KeyCode.letterV:
      guard FinderCutClipboard.hasPendingMove, let folder = FinderScripting.currentFolder() else {
        // No pending cut means an ordinary paste, which Finder already handles.
        return .pass
      }
      let files = FinderCutClipboard.pending
      FinderCutClipboard.clear()
      try? TransferDestinations.transfer(files, to: folder, move: true)
      return .swallow

    default:
      return .pass
    }
  }
}

/// `FIND-05` / `FIND-06` — Delete moves to Trash; Delete alone goes back.
@MainActor
public final class FinderDeleteKeys: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-05",
    title: "Delete moves files to the Trash",
    blurb: "⌫ trashes the selection instead of needing ⌘⌫.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  override public var targetBundleID: String {
    "com.apple.finder"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.delete, event.hasExactly([]) else {
      return .pass
    }

    // With nothing selected, Delete means "go back" rather than "trash nothing".
    guard !FinderScripting.selection().isEmpty else {
      FinderScripting.run("""
      tell application "System Events" to tell process "Finder"
        click menu item "Back" of menu "Go" of menu bar 1
      end tell
      """)
      return .swallow
    }

    FinderScripting.run("tell application \"Finder\" to delete (get selection)")
    return .swallow
  }
}

/// `FIND-02` — Return opens; Shift-Return renames.
@MainActor
public final class FinderReturnOpens: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-02",
    title: "Return opens files",
    blurb: "↩ opens the selection; ⇧↩ renames it.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  override public var targetBundleID: String {
    "com.apple.finder"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.returnKey else {
      return .pass
    }

    if event.hasExactly(.maskShift) {
      // Shift-Return takes over what Return normally did.
      FinderScripting.run("""
      tell application "System Events" to tell process "Finder"
        keystroke return
      end tell
      """)
      return .swallow
    }

    guard event.hasExactly([]), !FinderScripting.selection().isEmpty else {
      return .pass
    }
    FinderScripting.run("tell application \"Finder\" to open (get selection)")
    return .swallow
  }
}

/// `FIND-04` — Option-N makes a new text file.
@MainActor
public final class FinderNewTextFileKey: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-04",
    title: "New text file with ⌥N",
    blurb: "Creates an empty text file in the front Finder window.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  override public var targetBundleID: String {
    "com.apple.finder"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.letterN, event.hasExactly(.maskAlternate),
          let folder = FinderScripting.currentFolder()
    else {
      return .pass
    }

    let file = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("untitled.txt")
    )
    try? Data().write(to: file)
    NSWorkspace.shared.activateFileViewerSelecting([file])
    return .swallow
  }
}

/// `APPX-03` — Delete and Shift-Delete navigate Safari's history.
@MainActor
public final class SafariDeleteNavigation: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "APPX-03",
    title: "Delete goes back in Safari",
    blurb: "⌫ goes back and ⇧⌫ goes forward, as on Windows.",
    category: .appIntegrations,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring]
  )

  override public var targetBundleID: String {
    "com.apple.Safari"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.delete else {
      return .pass
    }

    // Typing in a text field must still delete text, so a Delete with a focused
    // editable element is left alone.
    if AXAccess.focusedElementIsEditable() {
      return .pass
    }

    if event.hasExactly([]) {
      Self.send(keyCode: KeyCode.leftBracket, flags: .maskCommand)
      return .swallow
    }
    if event.hasExactly(.maskShift) {
      Self.send(keyCode: KeyCode.rightBracket, flags: .maskCommand)
      return .swallow
    }
    return .pass
  }

  private static func send(keyCode: Int64, flags: CGEventFlags) {
    let source = CGEventSource(stateID: .combinedSessionState)
    let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: false)
    down?.flags = flags
    up?.flags = flags
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }
}
