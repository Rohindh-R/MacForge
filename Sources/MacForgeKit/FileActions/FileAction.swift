import Foundation

/// Stable identifier for a file action, independent of the surfaces that expose it.
public struct FileActionID: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral {
  public let rawValue: String

  public init(rawValue: String) {
    self.rawValue = rawValue
  }

  public init(stringLiteral value: String) {
    rawValue = value
  }
}

/// What an action produced, so each surface can present it in its own way.
public enum FileActionOutcome: Equatable, Sendable {
  /// Nothing to show. The effect was on disk.
  case silent

  /// Text that belongs on the clipboard.
  case clipboard(String)

  /// Something worth telling the user, such as a comparison result.
  case message(String)
}

/// One operation on a file selection.
///
/// The same implementation is exposed through the Finder context menu, the Services
/// menu, and Shortcuts. Writing it three times would be three times the bugs, so the
/// operation lives here and each surface is a thin adapter over this registry.
@MainActor
public protocol FileAction: AnyObject {
  static var id: FileActionID { get }
  static var title: String { get }

  /// Checklist entries this satisfies, one per surface it is exposed through.
  ///
  /// A single implementation covers a `CTX-` entry and an `SVC-` entry; both are only
  /// genuinely shipped once the matching surface carries it.
  static var featureIDs: [FeatureID] { get }

  init()

  /// Whether the action makes sense for a selection.
  ///
  /// Surfaces use this to hide entries that would fail, rather than offering something
  /// that errors when clicked.
  func accepts(_ urls: [URL]) -> Bool

  /// Runs the action.
  func perform(on urls: [URL]) async throws -> FileActionOutcome
}

public extension FileAction {
  /// Most actions need at least one file and no more.
  func accepts(_ urls: [URL]) -> Bool {
    !urls.isEmpty
  }
}

/// The catalogue of file actions.
///
/// Deliberately separate from ``FeatureRegistry``: features are things the user turns
/// on, while file actions are operations offered against a selection. Conflating them
/// would put "Copy Path" in the settings list with a meaningless on/off switch.
@MainActor
public final class FileActionRegistry {
  public private(set) var actions: [any FileAction] = []

  public init() {}

  public func register(_ type: any FileAction.Type) {
    precondition(
      !actions.contains { Swift.type(of: $0).id == type.id },
      "Duplicate file action ID: \(type.id.rawValue)"
    )
    actions.append(type.init())
  }

  public func action(id: FileActionID) -> (any FileAction)? {
    actions.first { type(of: $0).id == id }
  }

  /// Actions that apply to a selection, in registration order.
  public func actions(for urls: [URL]) -> [any FileAction] {
    actions.filter { $0.accepts(urls) }
  }

  /// Every checklist entry covered by the registered actions.
  public var coveredFeatureIDs: Set<FeatureID> {
    Set(actions.flatMap { type(of: $0).featureIDs })
  }
}
