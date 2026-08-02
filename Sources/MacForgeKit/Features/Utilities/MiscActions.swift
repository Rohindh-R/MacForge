import AppKit
import Foundation

/// `UTIL-14` — Show the desktop.
@MainActor
public final class ShowDesktop: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-14",
    title: "Show the desktop",
    blurb: "Moves every window aside to reveal the desktop.",
    category: .utilities,
    permissions: [.accessibility]
  )

  /// The key macOS binds Show Desktop to.
  private static let showDesktopKey: CGKeyCode = 103 // F11

  public init() {}

  public func perform() async throws {
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }

    // There is no public API for Show Desktop, so the system shortcut is synthesised.
    // Posting to the HID tap rather than the session tap means MacForge's own event
    // taps do not see it and cannot swallow it.
    let source = CGEventSource(stateID: .combinedSessionState)
    let down = CGEvent(keyboardEventSource: source, virtualKey: Self.showDesktopKey, keyDown: true)
    let up = CGEvent(keyboardEventSource: source, virtualKey: Self.showDesktopKey, keyDown: false)
    down?.flags = .maskSecondaryFn
    up?.flags = .maskSecondaryFn
    down?.post(tap: .cghidEventTap)
    up?.post(tap: .cghidEventTap)
  }
}

/// `UTIL-09` — Hide the pointer when it has not moved for a while.
@MainActor
public final class HidePointerWhenIdle: Tweak {
  static let delayOption = "delay"

  public static let metadata = FeatureMetadata(
    id: "UTIL-09",
    title: "Hide the pointer when idle",
    blurb: "Takes the pointer off screen after it stops moving, until you move it again.",
    category: .utilities,
    options: [
      FeatureOption(
        id: delayOption,
        title: "Hide after",
        kind: .duration(default: 5, choices: [3, 5, 10, 30])
      )
    ]
  )

  private var timer: Timer?
  private var lastLocation: NSPoint?
  private var idleFor: TimeInterval = 0
  private var isHidden = false

  public init() {}

  private var delay: TimeInterval {
    TimeInterval(options.integer(Self.delayOption, default: 5))
  }

  public func activate() throws {
    guard timer == nil else {
      return
    }
    lastLocation = NSEvent.mouseLocation
    idleFor = 0

    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  public func deactivate() {
    timer?.invalidate()
    timer = nil
    // Never leave the pointer hidden because the tweak was switched off.
    reveal()
  }

  func tick(step: TimeInterval = 1) {
    let location = NSEvent.mouseLocation

    guard location == lastLocation else {
      lastLocation = location
      idleFor = 0
      reveal()
      return
    }

    idleFor += step
    guard idleFor >= delay, !isHidden else {
      return
    }
    NSCursor.hide()
    isHidden = true
  }

  private func reveal() {
    guard isHidden else {
      return
    }
    NSCursor.unhide()
    isHidden = false
  }
}

/// `UTIL-19` — Reset an app's privacy permissions.
///
/// Useful when an app has got itself into a state where macOS will not re-prompt.
@MainActor
public final class ResetPrivacyPermissions: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-19",
    title: "Reset an app's privacy permissions",
    blurb: "Clears an app's granted permissions so macOS asks again next time.",
    category: .utilities
  )

  public init() {}

  public func perform() async throws {
    let panel = NSOpenPanel()
    panel.title = "Reset Permissions For"
    panel.prompt = "Reset"
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let app = panel.url,
          let identifier = Bundle(url: app)?.bundleIdentifier
    else {
      return
    }

    // `tccutil reset All` clears every category for one app; resetting without a
    // bundle identifier would wipe permissions for everything on the Mac.
    try Shell.run("/usr/bin/tccutil", ["reset", "All", identifier])
  }
}

/// `UTIL-20` — Back up or restore an app's settings.
@MainActor
public final class ExportAppSettings: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-20",
    title: "Export an app's settings",
    blurb: "Saves an app's preferences to a file you can restore later.",
    category: .utilities
  )

  public init() {}

  public func perform() async throws {
    let picker = NSOpenPanel()
    picker.title = "Export Settings For"
    picker.prompt = "Choose"
    picker.directoryURL = URL(fileURLWithPath: "/Applications")
    picker.allowedContentTypes = [.application]
    picker.allowsMultipleSelection = false

    guard picker.runModal() == .OK, let app = picker.url,
          let identifier = Bundle(url: app)?.bundleIdentifier
    else {
      return
    }

    let save = NSSavePanel()
    save.title = "Export Settings"
    save.nameFieldStringValue = "\(identifier).plist"
    guard save.runModal() == .OK, let destination = save.url else {
      return
    }

    let text = try Shell.run("/usr/bin/defaults", ["export", identifier, "-"])
    guard !text.isEmpty else {
      throw FeatureError.failed(reason: "\(identifier) has no saved settings to export.")
    }
    try Data(text.utf8).write(to: destination)
  }
}

/// `APP-06` — Launch a chosen app from a keyboard shortcut.
@MainActor
public final class LaunchChosenApp: FeatureAction {
  static let appOption = "app"

  public static let metadata = FeatureMetadata(
    id: "APP-06",
    title: "Launch an app",
    blurb: "Opens an app you pick. Give it a shortcut to launch from anywhere.",
    category: .apps,
    tags: [.highlight]
  )

  public init() {}

  /// The app to launch, chosen the first time the action runs.
  static var chosenApp: URL? {
    get {
      UserDefaults.standard.string(forKey: "feature.APP-06.option.app")
        .map { URL(fileURLWithPath: $0) }
    }
    set {
      UserDefaults.standard.set(newValue?.path, forKey: "feature.APP-06.option.app")
    }
  }

  public func perform() async throws {
    // Asking on first use rather than requiring a trip to settings first: the action
    // is useless without a choice, so the choice is part of running it.
    let app = Self.chosenApp ?? Self.chooseApp()
    guard let app else {
      return
    }
    Self.chosenApp = app

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
  }

  static func chooseApp() -> URL? {
    let panel = NSOpenPanel()
    panel.title = "Choose an App to Launch"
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

/// `FIND-11` — Move or copy the Finder selection to a folder.
@MainActor
public final class MoveFinderSelection: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "FIND-11",
    title: "Move the Finder selection",
    blurb: "Moves what is selected in Finder to a folder you pick.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.automation]
  )

  public init() {}

  public func perform() async throws {
    let selection = FinderScripting.selection()
    guard !selection.isEmpty else {
      throw FeatureError.failed(reason: "Nothing is selected in Finder.")
    }
    guard let folder = TransferDestinations.choose(prompt: "Move") else {
      return
    }
    try TransferDestinations.transfer(selection, to: folder, move: true)
  }
}
