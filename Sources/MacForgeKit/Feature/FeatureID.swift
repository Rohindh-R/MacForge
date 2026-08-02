import Foundation

/// Stable identifier for a feature, matching the IDs used in `docs/FEATURES.md`.
///
/// IDs are part of the persisted settings format. Never rename one — a renamed ID
/// silently resets that feature to its default for every existing user.
public struct FeatureID: Hashable, Sendable, Codable, RawRepresentable {
  public let rawValue: String

  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

extension FeatureID: ExpressibleByStringLiteral {
  public init(stringLiteral value: String) {
    self.init(rawValue: value)
  }
}

extension FeatureID: CustomStringConvertible {
  public var description: String {
    rawValue
  }
}
