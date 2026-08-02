import Foundation

/// What a system preference held before MacForge changed it.
///
/// The type is part of the value. `defaults` stores booleans, integers, floats, and
/// strings distinctly, and restoring a float as a boolean would silently change the
/// stored type — so the original type is preserved rather than inferred from the value.
public enum PriorValue: Equatable, Sendable {
  /// The key was never set, so macOS's own default applied. Restoring means removing
  /// the key, which is not the same as writing `false`.
  case unset
  case bool(Bool)

  /// A whole number. Kept separate from ``number(_:)`` because `defaults` reports
  /// integer and float as different types, and restoring an integer through a
  /// floating-point write silently retypes the preference.
  case integer(Int)
  case number(Double)
  case string(String)

  /// A type MacForge cannot record, such as an array or dictionary.
  ///
  /// A tweak that finds this must refuse to run: it cannot promise to put the value
  /// back, and overwriting it would destroy something the user configured.
  case unsupported
}

/// Remembers what a system preference held before a tweak changed it, so disabling the
/// tweak puts the setting back rather than guessing.
///
/// Capture happens once and survives relaunch. Without that, re-activating on the next
/// launch would record MacForge's own value as the original and the user's real setting
/// would be lost the first time they toggled the tweak off.
public struct TweakStateRecorder {
  private let defaults: UserDefaults
  private let storageKey: String

  /// - Parameter key: Distinguishes recordings when one feature changes more than one
  ///   preference. Omit it for the single-preference case.
  public init(featureID: FeatureID, key: String? = nil, defaults: UserDefaults = .standard) {
    self.defaults = defaults
    let base = "feature.\(featureID.rawValue).priorValue"
    storageKey = key.map { "\(base).\($0)" } ?? base
  }

  /// Records the system's current value, unless something is already recorded.
  public func captureIfNeeded(_ current: PriorValue) {
    guard recorded() == nil else { return }
    defaults.set(Self.encode(current), forKey: storageKey)
  }

  /// What was recorded, or `nil` if this tweak has never been activated.
  public func recorded() -> PriorValue? {
    guard let raw = defaults.string(forKey: storageKey) else { return nil }
    return Self.decode(raw)
  }

  /// Forgets the recording, so the next activation captures fresh state.
  public func clear() {
    defaults.removeObject(forKey: storageKey)
  }

  /// Tagged so the type survives the round trip, and so "unset" stays representable.
  static func encode(_ value: PriorValue) -> String {
    switch value {
    case .unset: "unset"
    case let .bool(flag): "bool:\(flag)"
    case let .integer(value): "int:\(value)"
    case let .number(number): "num:\(number)"
    case let .string(text): "str:\(text)"
    case .unsupported: "unsupported"
    }
  }

  static func decode(_ raw: String) -> PriorValue? {
    switch raw {
    case "unset": .unset
    case "unsupported": .unsupported
    default: decodeTagged(raw)
    }
  }

  /// Decodes the `tag:body` forms. Split out from ``decode(_:)`` to keep each branch
  /// count low enough to read at a glance.
  private static func decodeTagged(_ raw: String) -> PriorValue? {
    guard let separator = raw.firstIndex(of: ":") else {
      return nil
    }
    let tag = raw[raw.startIndex ..< separator]
    let body = String(raw[raw.index(after: separator)...])

    switch tag {
    case "bool": return Bool(body).map(PriorValue.bool)
    case "int": return Int(body).map(PriorValue.integer)
    case "num": return Double(body).map(PriorValue.number)
    case "str": return .string(body)
    default: return nil
    }
  }
}
