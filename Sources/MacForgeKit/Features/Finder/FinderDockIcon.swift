import AppKit
import Foundation

/// What clicking the Finder's Dock icon should do instead of what it does.
public enum FinderDockIconBehaviour: Int, CaseIterable, Sendable {
  /// A new Finder window at a folder of your choosing.
  case openChosenFolder = 0

  /// Some other app entirely, for anyone who has replaced the Finder.
  case openChosenApp = 1

  public var title: String {
    switch self {
    case .openChosenFolder: "Open a folder in a new window"
    case .openChosenApp: "Open a different app"
    }
  }
}

/// `FIND-14` / `FIND-16` — Change what the Finder's Dock icon does.
///
/// Clicking the Finder brings back whatever windows were left lying about, which is
/// rarely what anyone wants from it. This makes the click mean one thing: a new window
/// somewhere useful, or a different file manager altogether.
@MainActor
public final class FinderDockIconBehaviours: Tweak {
  static let behaviourOption = "behaviour"
  static let folderOption = "folder"
  static let appOption = "app"

  public static let metadata = FeatureMetadata(
    id: "FIND-14",
    title: "Change what the Finder's Dock icon does",
    blurb: "Clicking the Finder in the Dock opens a folder you choose, or hands over to "
      + "a different file manager.",
    category: .finder,
    tags: [.fragile],
    permissions: [.inputMonitoring, .accessibility],
    options: [
      FeatureOption(
        id: behaviourOption,
        title: "Clicking the Finder",
        kind: .number(default: 0, range: 0 ... 1)
      ),
      FeatureOption(
        id: folderOption,
        title: "Folder to open",
        kind: .folder(default: FileManager.default.homeDirectoryForCurrentUser)
      )
    ]
  )

  /// The Finder's Dock item, by the subrole the Dock gives it.
  ///
  /// Matched on subrole rather than title, which is localised — the Dock calls it
  /// "Finder" in English and something else everywhere else.
  static let finderSubrole = "AXApplicationDockItem"
  static let finderBundleID = "com.apple.finder"

  private var registered = false

  public init() {}

  var behaviour: FinderDockIconBehaviour {
    FinderDockIconBehaviour(rawValue: options.integer(Self.behaviourOption, default: 0))
      ?? .openChosenFolder
  }

  /// The folder to open, defaulting to home rather than to nothing, so the feature does
  /// something sensible before it is configured.
  var folder: URL {
    options.url(Self.folderOption) ?? FileManager.default.homeDirectoryForCurrentUser
  }

  /// The replacement app. Asked for on first use, as ``LaunchChosenApp`` does, because
  /// the behaviour is meaningless without one.
  var replacementApp: URL? {
    get { options.url(Self.appOption) }
    set { options.setURL(newValue, for: Self.appOption) }
  }

  public func activate() throws {
    guard !registered else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: 1 << CGEventType.leftMouseDown.rawValue
    ) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    registered = false
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    guard let item = DockAccess.item(at: event.event.location),
          Self.isFinder(item)
    else {
      return .pass
    }

    switch behaviour {
    case .openChosenFolder:
      NSWorkspace.shared.open(folder)
      return .swallow
    case .openChosenApp:
      return openReplacement()
    }
  }

  /// Whether a Dock item is the Finder.
  ///
  /// The Dock does not publish a bundle identifier, so the item is confirmed by asking
  /// which running app carries the title it does.
  static func isFinder(_ item: DockItem) -> Bool {
    guard item.subrole == finderSubrole else {
      return false
    }
    return DockAccess.runningApplication(for: item)?.bundleIdentifier == finderBundleID
  }

  private func openReplacement() -> EventDisposition {
    guard let app = replacementApp ?? Self.chooseApp() else {
      // Nothing chosen means the click should do what it always did, rather than
      // vanishing into a feature that is not set up yet.
      return .pass
    }
    replacementApp = app

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    return .swallow
  }

  static func chooseApp() -> URL? {
    let panel = NSOpenPanel()
    panel.title = "Choose the App to Open Instead of the Finder"
    panel.prompt = "Choose"
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK else {
      return nil
    }
    return panel.url
  }
}
