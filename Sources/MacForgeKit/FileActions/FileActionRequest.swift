import Foundation

/// A request to run a file action, encoded so it can cross a process boundary.
///
/// The Finder context menu lives in a Finder Sync extension, which macOS forces to be
/// sandboxed even though the host app is not. The extension therefore cannot do the
/// work itself — it forwards the request to the host, which is unsandboxed and holds
/// the single implementation of every action.
///
/// The transport is a custom URL scheme rather than an app group. Both work, but an app
/// group needs a provisioning profile with a matching group entitlement, whereas a URL
/// scheme works with any signing configuration, including a local build.
public struct FileActionRequest: Equatable, Sendable {
  public static let scheme = "macforge"
  public static let host = "run"

  public let actionID: FileActionID
  public let urls: [URL]

  /// Optional variant, such as which checksum algorithm to use.
  public let variant: String?

  public init(actionID: FileActionID, urls: [URL], variant: String? = nil) {
    self.actionID = actionID
    self.urls = urls
    self.variant = variant
  }

  /// Encodes the request as a `macforge://run` URL.
  ///
  /// Paths go in as repeated query items rather than one joined value, so a path
  /// containing the separator cannot split into two.
  public func url() -> URL? {
    var components = URLComponents()
    components.scheme = Self.scheme
    components.host = Self.host

    var items = [URLQueryItem(name: "action", value: actionID.rawValue)]
    if let variant {
      items.append(URLQueryItem(name: "variant", value: variant))
    }
    items.append(contentsOf: urls.map { URLQueryItem(name: "path", value: $0.path) })
    components.queryItems = items

    return components.url
  }

  /// Decodes a request, or `nil` if the URL is not one.
  ///
  /// Rejects anything that is not the expected scheme and host, so an unrelated URL
  /// handed to the app cannot be coaxed into running an action.
  public static func decode(_ url: URL) -> FileActionRequest? {
    guard url.scheme?.lowercased() == scheme,
          url.host?.lowercased() == host,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let items = components.queryItems
    else {
      return nil
    }

    guard let action = items.first(where: { $0.name == "action" })?.value,
          !action.isEmpty
    else {
      return nil
    }

    let paths = items.filter { $0.name == "path" }.compactMap(\.value)
    guard !paths.isEmpty else {
      return nil
    }

    return FileActionRequest(
      actionID: FileActionID(rawValue: action),
      urls: paths.map { URL(fileURLWithPath: $0) },
      variant: items.first { $0.name == "variant" }?.value
    )
  }
}
