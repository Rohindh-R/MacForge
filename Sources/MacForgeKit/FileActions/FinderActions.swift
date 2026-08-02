import AppKit
import Foundation

/// Finder's colour labels, in the order Finder shows them.
public enum FinderLabel: Int, CaseIterable, Sendable {
  case none = 0
  case grey = 1
  case green = 2
  case purple = 3
  case blue = 4
  case yellow = 5
  case red = 6
  case orange = 7

  public var title: String {
    switch self {
    case .none: "No Colour"
    case .grey: "Grey"
    case .green: "Green"
    case .purple: "Purple"
    case .blue: "Blue"
    case .yellow: "Yellow"
    case .red: "Red"
    case .orange: "Orange"
    }
  }
}

/// `CTX-26` — Set a Finder colour label.
@MainActor
public final class FolderColorAction: FileAction {
  public static let id: FileActionID = "folder-color"
  public static let title = "Folder Colour"
  public static let featureIDs: [FeatureID] = ["CTX-26"]

  /// Which label to apply. Surfaces offering a submenu set this per invocation.
  public var label: FinderLabel = .none

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    for url in urls {
      try Self.setLabel(label, on: url)
    }
    return .silent
  }

  /// Applies a label using the `labelNumber` resource value.
  ///
  /// Setting it directly rather than through Finder means the change applies to items
  /// Finder is not currently showing, and does not need Automation permission.
  static func setLabel(_ label: FinderLabel, on url: URL) throws {
    var url = url
    var values = URLResourceValues()
    values.labelNumber = label.rawValue
    do {
      try url.setResourceValues(values)
    } catch {
      throw FeatureError.failed(
        reason: "Could not label \(url.lastPathComponent): \(error.localizedDescription)"
      )
    }
  }

  static func label(of url: URL) -> FinderLabel {
    let number = (try? url.resourceValues(forKeys: [.labelNumberKey]))?.labelNumber ?? 0
    return FinderLabel(rawValue: number) ?? .none
  }
}

/// `CTX-27` / `SVC-20` — Show or hide hidden files in Finder.
@MainActor
public final class ToggleHiddenFilesAction: FileAction {
  public static let id: FileActionID = "toggle-hidden-files"
  public static let title = "Toggle Hidden Files"
  public static let featureIDs: [FeatureID] = ["CTX-27", "SVC-20"]

  static let key = "AppleShowAllFiles"

  public init() {}

  /// Applies to any selection, including none — it is a view setting, not a file one.
  public func accepts(_ urls: [URL]) -> Bool {
    true
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let showing = SystemDefaults.bool(Self.key, in: .finder, default: false)
    try SystemDefaults.setBool(!showing, key: Self.key, in: .finder)
    return .message(showing ? "Hidden files are now hidden." : "Hidden files are now shown.")
  }
}

/// `CTX-31` / `SVC-19` — Invert the Finder selection.
@MainActor
public final class InvertSelectionAction: FileAction {
  public static let id: FileActionID = "invert-selection"
  public static let title = "Invert Selection"
  public static let featureIDs: [FeatureID] = ["CTX-31", "SVC-19", "FIND-10"]

  private static let source = """
  tell application "Finder"
    if (count of windows) is 0 then return
    set theWindow to front window
    set everything to every item of (folder of theWindow)
    set chosen to selection
    set inverted to {}
    repeat with anItem in everything
      if anItem is not in chosen then set end of inverted to anItem
    end repeat
    select inverted
  end tell
  """

  public init() {}

  /// Works on whatever Finder currently shows, so it needs no selection of its own.
  public func accepts(_ urls: [URL]) -> Bool {
    true
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    try AppleScriptRunner.run(Self.source)
    return .silent
  }
}

/// `CTX-12` — Open a folder with a chosen app.
///
/// Separate from ``OpenWithAction`` because the panel should default to apps that
/// declare folder support, and because Finder offers the two entries separately.
@MainActor
public final class OpenFolderWithAction: FileAction {
  public static let id: FileActionID = "open-folder-with"
  public static let title = "Open Folder With"
  public static let featureIDs: [FeatureID] = ["CTX-12"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let panel = NSOpenPanel()
    panel.title = "Open Folder With"
    panel.prompt = "Open"
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let app = panel.url else {
      return .silent
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    try await NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration)
    return .silent
  }
}

/// `CTX-18` / `CTX-19` — Offer the system share sheet.
@MainActor
public final class ShareAction: FileAction {
  public static let id: FileActionID = "share"
  public static let title = "Share…"
  public static let featureIDs: [FeatureID] = ["CTX-18", "CTX-19"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    // The picker is a popover and needs a view to anchor to. Invoked from Finder there
    // is no MacForge window on screen, so an invisible anchor window is placed at the
    // centre of the screen for the sheet to hang from.
    let anchor = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1, height: 1),
      styleMask: [.borderless],
      backing: .buffered,
      defer: false
    )
    anchor.level = .floating
    anchor.alphaValue = 0
    anchor.center()
    anchor.orderFrontRegardless()

    guard let view = anchor.contentView else {
      throw FeatureError.failed(reason: "Could not show the share sheet.")
    }

    let picker = NSSharingServicePicker(items: urls)
    picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    return .silent
  }
}

/// `CTX-02` — Make a file from one of the user's templates.
///
/// Templates live in `~/Library/Application Support/MacForge/Templates`. Anything put
/// there appears in the menu, so adding a template needs no code.
@MainActor
public final class NewFromTemplateAction: FileAction {
  public static let id: FileActionID = "new-from-template"
  public static let title = "New From Template"
  public static let featureIDs: [FeatureID] = ["CTX-02"]

  /// Which template to use. Surfaces offering a submenu set this per invocation.
  public var templateName: String?

  public init() {}

  public static var templatesFolder: URL? {
    FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
      .appendingPathComponent("MacForge/Templates", isDirectory: true)
  }

  /// Templates the user has installed.
  public static func templates() -> [URL] {
    guard let folder = templatesFolder else { return [] }
    return ((try? FileManager.default.contentsOfDirectory(
      at: folder,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles]
    )) ?? []).sorted { $0.lastPathComponent < $1.lastPathComponent }
  }

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0]) && !Self.templates().isEmpty
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let available = Self.templates()
    guard let template = available.first(where: { $0.lastPathComponent == templateName })
      ?? available.first
    else {
      throw FeatureError.unsupported(reason: "no templates are installed")
    }

    let destination = FolderHousekeeping.nonCollidingDestination(
      urls[0].appendingPathComponent(template.lastPathComponent)
    )
    do {
      try FileManager.default.copyItem(at: template, to: destination)
    } catch {
      throw FeatureError.failed(reason: error.localizedDescription)
    }
    NSWorkspace.shared.activateFileViewerSelecting([destination])
    return .silent
  }
}

/// `CTX-17` — Move or copy whatever is on the clipboard into this folder.
@MainActor
public final class PasteHereAction: FileAction {
  public static let id: FileActionID = "paste-here"
  public static let title = "Copy Here"
  public static let featureIDs: [FeatureID] = ["CTX-17"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && FolderHousekeeping.isDirectory(urls[0]) && !Self.clipboardFiles().isEmpty
  }

  /// File URLs currently on the clipboard.
  static func clipboardFiles() -> [URL] {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    return NSPasteboard.general.readObjects(
      forClasses: [NSURL.self],
      options: options
    ) as? [URL] ?? []
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let files = Self.clipboardFiles()
    guard !files.isEmpty else {
      throw FeatureError.failed(reason: "There are no files on the clipboard.")
    }
    try TransferDestinations.transfer(files, to: urls[0], move: false)
    return .message("Copied \(files.count) item(s) here.")
  }
}
