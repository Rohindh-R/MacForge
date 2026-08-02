import Foundation

/// Reports files that appear in a folder.
///
/// Uses a filesystem event source rather than polling, so a folder that never changes
/// costs nothing. The directory only reports *that* it changed, so the contents are
/// diffed against the previous listing to work out which files are new.
@MainActor
public final class FolderWatcher {
  private let folder: URL
  private let onNewFiles: ([URL]) -> Void

  private var source: DispatchSourceFileSystemObject?
  private var descriptor: CInt = -1
  private var known: Set<String> = []

  public init(folder: URL, onNewFiles: @escaping ([URL]) -> Void) {
    self.folder = folder
    self.onNewFiles = onNewFiles
  }

  public func start() throws {
    guard source == nil else {
      return
    }

    // Files already present are not new. Without this, enabling a tweak would act on
    // the entire existing folder at once.
    known = Self.names(in: folder)

    let descriptor = open(folder.path, O_EVTONLY)
    guard descriptor >= 0 else {
      throw FeatureError.failed(reason: "Could not watch \(folder.lastPathComponent).")
    }
    self.descriptor = descriptor

    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor,
      eventMask: [.write, .rename],
      queue: .main
    )
    source.setEventHandler { [weak self] in
      MainActor.assumeIsolated { self?.checkForNewFiles() }
    }
    source.setCancelHandler { [descriptor] in
      close(descriptor)
    }
    source.resume()
    self.source = source
  }

  public func stop() {
    source?.cancel()
    source = nil
    descriptor = -1
    known.removeAll()
  }

  private func checkForNewFiles() {
    let current = Self.names(in: folder)
    let added = current.subtracting(known)
    known = current

    guard !added.isEmpty else {
      return
    }
    onNewFiles(added.map { folder.appendingPathComponent($0) })
  }

  private static func names(in folder: URL) -> Set<String> {
    let contents = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
    return Set(contents)
  }

  /// Whether a file has finished being written.
  ///
  /// Browsers write downloads to a `.download` or `.crdownload` placeholder and rename
  /// it on completion, so acting on the placeholder would open a partial file.
  public static func isComplete(_ url: URL) -> Bool {
    let partialExtensions: Set = ["download", "crdownload", "part", "partial", "tmp"]
    return !partialExtensions.contains(url.pathExtension.lowercased())
  }
}
