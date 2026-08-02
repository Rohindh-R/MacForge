import AppKit
import Foundation

/// `FIND-13` — Make Command-Q close Finder's windows rather than doing nothing.
///
/// Finder cannot be quit, so ⌘Q in Finder normally does nothing at all. Closing the
/// windows is what the keystroke was reaching for.
@MainActor
public final class FinderQuitClosesWindows: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-13",
    title: "⌘Q closes all Finder windows",
    blurb: "Finder cannot quit, so ⌘Q closes its windows instead of doing nothing.",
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
    guard event.keyCode == KeyCode.letterQ, event.hasExactly(.maskCommand) else {
      return .pass
    }
    FinderScripting.run("tell application \"Finder\" to close every window")
    return .swallow
  }
}

/// `FIND-03` — Reopen the Finder tab that was just closed.
///
/// Finder keeps no closed-tab history, so the folders are remembered here as tabs are
/// closed and reopened on request.
@MainActor
public final class FinderReopenClosedTab: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-03",
    title: "Reopen the last closed Finder tab",
    blurb: "⇧⌘T brings back the folder you just closed.",
    category: .finder,
    tags: [.windowsSwitcher],
    permissions: [.inputMonitoring, .automation]
  )

  /// Folders that were open, most recent last.
  private var history: [URL] = []
  private var lastSeen: Set<String> = []
  private var timer: Timer?

  override public var targetBundleID: String {
    "com.apple.finder"
  }

  public func activate() throws {
    try startTapping(id: Self.metadata.id.rawValue)

    // Finder emits no notification when a tab closes, so the open set is sampled and
    // anything that disappears is recorded as closed.
    let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.sampleOpenFolders() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    sampleOpenFolders()
  }

  public func deactivate() {
    stopTapping(id: Self.metadata.id.rawValue)
    timer?.invalidate()
    timer = nil
    history.removeAll()
    lastSeen.removeAll()
  }

  override public func handle(_ event: TappedEvent) -> EventDisposition {
    guard event.keyCode == KeyCode.letterT,
          event.hasExactly([.maskCommand, .maskShift]),
          let folder = history.popLast()
    else {
      return .pass
    }
    NSWorkspace.shared.open(folder)
    return .swallow
  }

  func sampleOpenFolders() {
    let current = Set(Self.openFolders().map(\.path))
    // A folder that was open and is not any more was closed.
    let closed = lastSeen.subtracting(current)

    for path in closed.sorted() {
      history.append(URL(fileURLWithPath: path))
    }
    // Bounded: this is a convenience, not a session restore.
    if history.count > 20 {
      history.removeFirst(history.count - 20)
    }
    lastSeen = current
  }

  static func openFolders() -> [URL] {
    let source = """
    tell application "Finder"
      set output to ""
      repeat with w in windows
        try
          set output to output & POSIX path of (target of w as alias) & linefeed
        end try
      end repeat
      return output
    end tell
    """
    guard let text = (try? AppleScriptRunner.string(source)) else {
      return []
    }
    return text.split(separator: "\n").map { URL(fileURLWithPath: String($0)) }
  }
}

/// `FIND-07` — Paste an image or text from the clipboard as a file.
@MainActor
public final class FinderPasteAsFile: AppKeyTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "FIND-07",
    title: "Paste clipboard contents as a file",
    blurb: "⌘V in Finder saves a copied image or snippet as a file.",
    category: .finder,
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
    guard event.keyCode == KeyCode.letterV, event.hasExactly(.maskCommand) else {
      return .pass
    }
    // A file copy is an ordinary paste and Finder already does the right thing.
    guard Self.clipboardFileURLs().isEmpty, let folder = FinderScripting.currentFolder() else {
      return .pass
    }
    guard let written = Self.writeClipboard(to: folder) else {
      return .pass
    }
    NSWorkspace.shared.activateFileViewerSelecting([written])
    return .swallow
  }

  static func clipboardFileURLs() -> [URL] {
    let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
    return NSPasteboard.general.readObjects(
      forClasses: [NSURL.self],
      options: options
    ) as? [URL] ?? []
  }

  /// The clipboard's image, re-encoded as PNG.
  static func clipboardImagePNG(_ pasteboard: NSPasteboard) -> Data? {
    guard let images = pasteboard.readObjects(forClasses: [NSImage.self]) as? [NSImage],
          let image = images.first,
          let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff)
    else {
      return nil
    }
    return bitmap.representation(using: .png, properties: [:])
  }

  /// Writes whatever is on the clipboard into a folder.
  ///
  /// - Returns: Where it landed, or `nil` if the clipboard holds nothing writable.
  static func writeClipboard(to folder: URL) -> URL? {
    let pasteboard = NSPasteboard.general

    // Images first: a copied screenshot also carries a text representation, and
    // saving that instead would lose the picture.
    if let png = clipboardImagePNG(pasteboard) {
      let destination = FolderHousekeeping.nonCollidingDestination(
        folder.appendingPathComponent("Pasted Image.png")
      )
      try? png.write(to: destination)
      return destination
    }

    guard let text = pasteboard.string(forType: .string), !text.isEmpty else {
      return nil
    }
    let destination = FolderHousekeeping.nonCollidingDestination(
      folder.appendingPathComponent("Pasted Text.txt")
    )
    try? Data(text.utf8).write(to: destination)
    return destination
  }
}
