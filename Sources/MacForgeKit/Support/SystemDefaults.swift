import Foundation

/// Reads and writes preferences belonging to other applications.
///
/// Many macOS behaviours are only configurable through another app's preference
/// domain — `com.apple.dock`, `com.apple.screencapture`. This works because MacForge is
/// not sandboxed; inside the sandbox these writes silently go to a container instead.
public enum SystemDefaults {
  /// A preference domain plus the process that must restart to notice a change.
  public struct Domain: Sendable, Equatable {
    public let identifier: String

    /// Process to restart after a write, or `nil` when the change applies immediately.
    public let restarts: String?

    public init(_ identifier: String, restarts: String? = nil) {
      self.identifier = identifier
      self.restarts = restarts
    }

    public static let dock = Domain("com.apple.dock", restarts: "Dock")
    public static let finder = Domain("com.apple.finder", restarts: "Finder")
    public static let screenCapture = Domain("com.apple.screencapture", restarts: "SystemUIServer")
    public static let global = Domain(kCFPreferencesAnyApplication as String)
  }

  /// Reads a preference, preserving its type and distinguishing "never set" from "false".
  public static func rawValue(_ key: String, in domain: Domain) -> PriorValue {
    guard let value = ownValue(key, in: domain) else {
      return .unset
    }

    // NSNumber bridges CFBoolean and CFNumber alike, so the CoreFoundation type ID is
    // what separates a real boolean from a numeric 0 or 1, and CFNumberIsFloatType is
    // what separates an integer from a float. `defaults` treats all three as distinct
    // types, and restoring through the wrong one retypes the preference.
    if let number = value as? NSNumber {
      if CFGetTypeID(value) == CFBooleanGetTypeID() {
        return .bool(number.boolValue)
      }
      return CFNumberIsFloatType(number as CFNumber)
        ? .number(number.doubleValue)
        : .integer(number.intValue)
    }

    if let text = value as? String {
      return .string(text)
    }

    return .unsupported
  }

  /// Reads a boolean preference.
  ///
  /// - Returns: The stored value, or `defaultValue` when the key is unset.
  public static func bool(_ key: String, in domain: Domain, default defaultValue: Bool) -> Bool {
    switch rawValue(key, in: domain) {
    case let .bool(value): value
    case let .integer(value): value != 0
    case let .number(value): value != 0
    default: defaultValue
    }
  }

  /// Writes a boolean preference and restarts the owning process if needed.
  public static func setBool(_ value: Bool, key: String, in domain: Domain) throws {
    try set(value as CFBoolean, key: key, in: domain)
  }

  /// Writes a floating-point preference and restarts the owning process if needed.
  public static func setDouble(_ value: Double, key: String, in domain: Domain) throws {
    try set(value as CFNumber, key: key, in: domain)
  }

  /// Writes a whole-number preference and restarts the owning process if needed.
  public static func setInt(_ value: Int, key: String, in domain: Domain) throws {
    try set(value as CFNumber, key: key, in: domain)
  }

  /// Removes a preference, restoring macOS's own default.
  public static func remove(key: String, in domain: Domain) throws {
    try set(nil, key: key, in: domain)
  }

  /// Reads an array preference, such as the Dock's list of persistent items.
  ///
  /// Arrays are outside ``PriorValue``, which models scalars, so features that change
  /// one are responsible for their own restore.
  public static func array(_ key: String, in domain: Domain) -> [Any]? {
    CFPreferencesCopyAppValue(key as CFString, domain.identifier as CFString) as? [Any]
  }

  /// Writes an array preference and restarts the owning process if needed.
  public static func setArray(_ value: [Any], key: String, in domain: Domain) throws {
    guard let list = value as CFArray? else {
      throw FeatureError.failed(reason: "Could not encode \(key) for \(domain.identifier).")
    }
    try set(list, key: key, in: domain)
  }

  /// Puts a previously recorded value back, with the type it originally had.
  ///
  /// - Throws: ``FeatureError/failed(reason:)`` if the recorded value cannot be written.
  public static func restore(_ prior: PriorValue, key: String, in domain: Domain) throws {
    switch prior {
    case .unset:
      try remove(key: key, in: domain)
    case let .bool(value):
      try setBool(value, key: key, in: domain)
    case let .integer(value):
      try setInt(value, key: key, in: domain)
    case let .number(value):
      try setDouble(value, key: key, in: domain)
    case let .string(value):
      try set(value as CFString, key: key, in: domain)
    case .unsupported:
      throw FeatureError.failed(
        reason: "MacForge cannot restore \(key) in \(domain.identifier); it was left unchanged."
      )
    }
  }

  /// What a domain holds itself, ignoring anything it merely inherits.
  ///
  /// `CFPreferencesCopyAppValue` walks the whole search chain, so asking Maps for
  /// `AppleLanguages` returns the *system* language list even when Maps has never had a
  /// setting of its own. That is the right answer for "what is in effect", and the
  /// wrong one for both the questions MacForge asks:
  ///
  /// - Recording a prior value. Capturing an inherited value and writing it back on
  ///   restore would plant a setting in a domain that never had one, which is a change
  ///   rather than an undo.
  /// - Asking whether the user has already set something. Every Mac inherits a system
  ///   language, so a feature guarding on that would refuse to run for everybody.
  ///
  /// Read with the same user and host the writes use, so what comes back is exactly
  /// what MacForge would overwrite.
  static func ownValue(_ key: String, in domain: Domain) -> CFPropertyList? {
    CFPreferencesCopyValue(
      key as CFString,
      domain.identifier as CFString,
      kCFPreferencesCurrentUser,
      kCFPreferencesAnyHost
    )
  }

  /// An array a domain holds itself. See ``ownValue(_:in:)``.
  public static func ownArray(_ key: String, in domain: Domain) -> [Any]? {
    ownValue(key, in: domain) as? [Any]
  }

  private static func set(_ value: CFPropertyList?, key: String, in domain: Domain) throws {
    CFPreferencesSetAppValue(key as CFString, value, domain.identifier as CFString)

    guard CFPreferencesAppSynchronize(domain.identifier as CFString) else {
      throw FeatureError.failed(reason: "Could not save \(key) to \(domain.identifier).")
    }

    if let restarts = domain.restarts {
      try Shell.restart(restarts)
    }
  }
}
