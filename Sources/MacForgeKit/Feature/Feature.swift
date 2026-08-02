import Foundation

/// Anything that appears in the feature list.
///
/// Features are split into two kinds, because macOS tweaks genuinely come in two
/// shapes and conflating them forces every call site to handle a meaningless case:
///
/// - ``Tweak`` — persistent behaviour that is on or off, such as Finder cut & paste.
/// - ``FeatureAction`` — a one-shot command, such as emptying the trash.
///
/// An action can additionally be bound to a hotkey, a menu item, or a Shortcuts
/// action; a tweak cannot, because there is nothing to invoke.
@MainActor
public protocol FeatureDescribing: AnyObject {
  static var metadata: FeatureMetadata { get }
  init()
}

public extension FeatureDescribing {
  /// Convenience access to the type's metadata from an instance.
  var metadata: FeatureMetadata {
    Self.metadata
  }
}

/// Persistent behaviour that can be switched on and off.
///
/// Implementations must be idempotent: ``activate()`` on an already-active tweak and
/// ``deactivate()`` on an inactive one must both be safe no-ops. ``FeatureManager``
/// guards against this, but tweaks are also reachable from tests and previews.
@MainActor
public protocol Tweak: FeatureDescribing {
  /// Installs whatever observers, taps, or overrides the tweak needs.
  ///
  /// - Throws: ``FeatureError`` if the tweak cannot start. The manager leaves the
  ///   feature disabled and surfaces the reason in the UI.
  func activate() throws

  /// Removes everything ``activate()`` installed. Must not throw — teardown runs
  /// during app termination where there is nothing useful to do with an error.
  func deactivate()
}

/// A one-shot command.
///
/// Named `FeatureAction` rather than `Action` to avoid colliding with the App Intents
/// and SwiftUI types of that name, which this module will sit alongside.
@MainActor
public protocol FeatureAction: FeatureDescribing {
  /// Runs the command once.
  ///
  /// - Throws: ``FeatureError`` if it could not complete.
  func perform() async throws
}

/// Why a feature could not activate or run.
public enum FeatureError: Error, LocalizedError, Equatable {
  /// A required permission has not been granted.
  case missingPermission(Permission)

  /// The feature depends on something not present on this machine.
  case unsupported(reason: String)

  /// The underlying system call failed.
  case failed(reason: String)

  public var errorDescription: String? {
    switch self {
    case let .missingPermission(permission):
      "MacForge needs \(permission.title) permission for this."
    case let .unsupported(reason):
      "Not supported on this Mac: \(reason)"
    case let .failed(reason):
      reason
    }
  }
}
