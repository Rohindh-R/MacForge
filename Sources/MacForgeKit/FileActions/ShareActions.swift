import AppKit
import Foundation

/// `CTX-22` / `SVC-05` — Send the selection with AirDrop.
@MainActor
public final class AirDropAction: FileAction {
  public static let id: FileActionID = "airdrop"
  public static let title = "AirDrop"
  public static let featureIDs: [FeatureID] = ["CTX-22", "SVC-05"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let service = NSSharingService(named: .sendViaAirDrop) else {
      throw FeatureError.unsupported(reason: "AirDrop is not available on this Mac")
    }
    guard service.canPerform(withItems: urls) else {
      throw FeatureError.failed(reason: "These items cannot be sent with AirDrop.")
    }
    service.perform(withItems: urls)
    return .silent
  }
}

/// `CTX-23` / `SVC-08` — Start a new mail message with the selection attached.
@MainActor
public final class EmailAction: FileAction {
  public static let id: FileActionID = "email"
  public static let title = "Email"
  public static let featureIDs: [FeatureID] = ["CTX-23", "SVC-08"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let service = NSSharingService(named: .composeEmail) else {
      throw FeatureError.unsupported(reason: "no mail app is configured")
    }
    service.perform(withItems: urls)
    return .silent
  }
}

/// `CTX-36` — Print the selection on the default printer.
@MainActor
public final class PrintAction: FileAction {
  public static let id: FileActionID = "print"
  public static let title = "Print"
  public static let featureIDs: [FeatureID] = ["CTX-36"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty && urls.allSatisfy { !FolderHousekeeping.isDirectory($0) }
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    // `forPrinting` asks the opening app to print and close rather than stay open,
    // which is what a Print menu entry should do.
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.isForPrinting = true
    configuration.activates = false

    guard let app = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Preview"
    ) else {
      throw FeatureError.unsupported(reason: "Preview is not available to print with")
    }

    try await NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: configuration)
    return .silent
  }
}

/// `CTX-44` / `CTX-45` — Look an app up on the App Store.
@MainActor
public final class AppStoreAction: FileAction {
  public static let id: FileActionID = "app-store"
  public static let title = "Show on the App Store"
  public static let featureIDs: [FeatureID] = ["CTX-44", "CTX-45"]

  public init() {}

  public func accepts(_ urls: [URL]) -> Bool {
    urls.count == 1 && urls[0].pathExtension == "app" && Self.receiptExists(urls[0])
  }

  /// Whether an app came from the App Store.
  ///
  /// A receipt inside the bundle is what distinguishes a store download from a direct
  /// one; offering the entry for a directly-downloaded app would open a search that
  /// finds nothing.
  static func receiptExists(_ app: URL) -> Bool {
    FileManager.default.fileExists(
      atPath: app.appendingPathComponent("Contents/_MASReceipt/receipt").path
    )
  }

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard let bundle = Bundle(url: urls[0]), let identifier = bundle.bundleIdentifier else {
      throw FeatureError.failed(reason: "Could not read the app's identifier.")
    }
    guard let url = URL(string: "macappstore://apps.apple.com/app/id?bundleId=\(identifier)") else {
      throw FeatureError.failed(reason: "Could not build an App Store link.")
    }
    NSWorkspace.shared.open(url)
    return .silent
  }
}

/// `CTX-20` — Open the selection with a chosen app.
@MainActor
public final class OpenWithAction: FileAction {
  public static let id: FileActionID = "open-with"
  public static let title = "Open in App"
  public static let featureIDs: [FeatureID] = ["CTX-20"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    let panel = NSOpenPanel()
    panel.title = "Open With"
    panel.prompt = "Open"
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = false

    guard panel.runModal() == .OK, let app = panel.url else {
      return .silent
    }

    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    try await NSWorkspace.shared.open(
      urls,
      withApplicationAt: app,
      configuration: configuration
    )
    return .silent
  }
}

/// `CTX-32` — Delete the selection without going through the Trash.
///
/// Asks first, every time. This is the only action in the catalogue that destroys data
/// with no way back, so it never runs on a single click.
@MainActor
public final class DeleteImmediatelyAction: FileAction {
  public static let id: FileActionID = "delete-immediately"
  public static let title = "Delete Immediately"
  public static let featureIDs: [FeatureID] = ["CTX-32"]

  public init() {}

  public func perform(on urls: [URL]) async throws -> FileActionOutcome {
    guard Self.confirm(urls) else {
      return .silent
    }

    var failures: [String] = []
    for url in urls {
      do {
        try FileManager.default.removeItem(at: url)
      } catch {
        failures.append(url.lastPathComponent)
      }
    }

    guard failures.isEmpty else {
      throw FeatureError.failed(reason: "Could not delete: \(failures.joined(separator: ", "))")
    }
    return .message("Deleted \(urls.count) item(s).")
  }

  private static func confirm(_ urls: [URL]) -> Bool {
    let alert = NSAlert()
    alert.alertStyle = .critical
    alert.messageText = urls.count == 1
      ? "Delete \(urls[0].lastPathComponent) immediately?"
      : "Delete \(urls.count) items immediately?"
    alert.informativeText = "This cannot be undone. The items will not go to the Trash."
    alert.addButton(withTitle: "Delete")
    alert.addButton(withTitle: "Cancel")

    // Cancel is the default, so a stray Return key does not destroy anything.
    alert.buttons[1].keyEquivalent = "\r"
    alert.buttons[0].keyEquivalent = ""

    return alert.runModal() == .alertFirstButtonReturn
  }
}
