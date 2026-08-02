import AppKit
import Foundation
import MacForgeKit

/// Runs file actions requested over the `macforge://` URL scheme.
///
/// The Finder Sync extension is sandboxed and forwards its requests here, where the
/// work can actually be done. Any process can open a URL, so a request is treated as
/// untrusted input: it is parsed strictly, and it can only name an action that is
/// already in the registry.
@MainActor
enum URLRequestHandler {
  static func handle(_ urls: [URL]) {
    for url in urls {
      guard let request = FileActionRequest.decode(url) else {
        continue
      }
      run(request)
    }
  }

  private static func run(_ request: FileActionRequest) {
    guard let action = FileActionCatalog.shared.action(id: request.actionID) else {
      return
    }

    applyVariant(request.variant, to: action)

    Task { @MainActor in
      do {
        let message = try await FileActionCatalog.run(action, on: request.urls)
        if let message, Self.presentsMessage(request.actionID) {
          present(message, title: type(of: action).title)
        }
      } catch {
        present(error.localizedDescription, title: "MacForge")
      }
    }
  }

  /// Applies a request's variant, if the action has one.
  ///
  /// Only the checksum action takes a variant today. An unrecognised value is ignored
  /// rather than failing, so the action still runs with its default digest.
  private static func applyVariant(_ variant: String?, to action: any FileAction) {
    guard let variant, let checksum = action as? CopyChecksumAction else {
      return
    }
    guard let algorithm = ChecksumAlgorithm(rawValue: variant) else {
      return
    }
    checksum.algorithm = algorithm
  }

  /// Actions whose result is informational rather than a clipboard write.
  private static func presentsMessage(_ id: FileActionID) -> Bool {
    ["file-size", "media-dimensions", "file-dates", "app-info"].contains(id.rawValue)
  }

  private static func present(_ text: String, title: String) {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = text
    alert.runModal()
  }
}
