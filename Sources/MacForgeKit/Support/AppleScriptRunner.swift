import Foundation

/// Runs AppleScript and turns its failures into ``FeatureError``.
///
/// Several features have no public API and can only be driven through Apple Events.
/// Centralised here so the "user declined Automation permission" case is recognised in
/// one place rather than at each call site.
@MainActor
public enum AppleScriptRunner {
  /// Apple Event error for "user declined to allow this app to control that one".
  private static let notAuthorized = -1743

  /// Apple Event error for "the target app is not running / cannot be reached".
  private static let cannotConnect = -600

  /// Compiles and runs a script, discarding its result.
  ///
  /// - Throws: ``FeatureError/missingPermission(_:)`` if Automation was declined,
  ///   otherwise ``FeatureError/failed(reason:)``.
  public static func run(_ source: String) throws {
    _ = try execute(source)
  }

  /// Runs a script and returns its result as a string.
  ///
  /// - Returns: `nil` when the script returned something that is not text.
  public static func string(_ source: String) throws -> String? {
    try execute(source).stringValue
  }

  private static func execute(_ source: String) throws -> NSAppleEventDescriptor {
    guard let script = NSAppleScript(source: source) else {
      throw FeatureError.failed(reason: "Could not compile AppleScript.")
    }

    var errorInfo: NSDictionary?
    let result = script.executeAndReturnError(&errorInfo)

    guard let errorInfo else { return result }

    let code = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
    let message = errorInfo[NSAppleScript.errorMessage] as? String
      ?? "AppleScript failed with error \(code)."

    switch code {
    case notAuthorized:
      throw FeatureError.missingPermission(.automation)
    case cannotConnect:
      throw FeatureError.failed(reason: "Could not reach the target app.")
    default:
      throw FeatureError.failed(reason: message)
    }
  }
}
