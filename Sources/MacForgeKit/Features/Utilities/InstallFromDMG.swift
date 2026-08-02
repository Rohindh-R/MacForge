import AppKit
import Foundation

/// `UTIL-21` — Offer to install an app when its disk image is mounted.
///
/// The usual dance is: mount, drag to Applications, eject, delete the image. This
/// offers the copy step, and only offers — nothing is moved without a click.
@MainActor
public final class OfferToInstallFromDMG: Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-21",
    title: "Offer to install apps from disk images",
    blurb: "Asks whether to copy the app to Applications when you mount a disk image.",
    category: .utilities,
    tags: [.highlight]
  )

  private var observer: NSObjectProtocol?

  public init() {}

  public func activate() throws {
    guard observer == nil else {
      return
    }

    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didMountNotification,
      object: nil,
      queue: .main
    ) { notification in
      guard let volume = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL
      else {
        return
      }
      MainActor.assumeIsolated { Self.offerInstall(from: volume) }
    }
  }

  public func deactivate() {
    if let observer {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    observer = nil
  }

  /// The single app bundle at the root of a mounted volume, if there is exactly one.
  ///
  /// - Returns: `nil` when the volume has no app, or more than one. An image carrying
  ///   several apps is a bundle the user should choose from themselves, and guessing
  ///   which one they meant would install the wrong thing.
  static func installableApp(on volume: URL) -> URL? {
    let contents = try? FileManager.default.contentsOfDirectory(
      at: volume,
      includingPropertiesForKeys: nil,
      options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
    )
    let apps = (contents ?? []).filter { $0.pathExtension == "app" }
    return apps.count == 1 ? apps.first : nil
  }

  /// Where an app from a disk image should be copied.
  static func installDestination(for app: URL) -> URL {
    URL(fileURLWithPath: "/Applications").appendingPathComponent(app.lastPathComponent)
  }

  private static func offerInstall(from volume: URL) {
    guard let app = installableApp(on: volume) else {
      return
    }

    let name = app.deletingPathExtension().lastPathComponent
    let destination = installDestination(for: app)
    let alreadyInstalled = FileManager.default.fileExists(atPath: destination.path)

    let alert = NSAlert()
    alert.messageText = alreadyInstalled ? "Replace \(name)?" : "Install \(name)?"
    alert.informativeText = alreadyInstalled
      ? "\(name) is already in your Applications folder. Replace it with this copy?"
      : "Copy \(name) to your Applications folder?"
    alert.addButton(withTitle: alreadyInstalled ? "Replace" : "Install")
    alert.addButton(withTitle: "Not Now")

    guard alert.runModal() == .alertFirstButtonReturn else {
      return
    }

    do {
      try install(app, to: destination, replacing: alreadyInstalled)
    } catch {
      let failure = NSAlert()
      failure.messageText = "Could not install \(name)"
      failure.informativeText = error.localizedDescription
      failure.runModal()
    }
  }

  static func install(_ app: URL, to destination: URL, replacing: Bool) throws {
    let manager = FileManager.default

    if replacing {
      // Move the old copy to the Trash rather than deleting it, so a bad update can
      // still be recovered.
      try manager.trashItem(at: destination, resultingItemURL: nil)
    }

    do {
      try manager.copyItem(at: app, to: destination)
    } catch {
      throw FeatureError.failed(reason: error.localizedDescription)
    }
  }
}
