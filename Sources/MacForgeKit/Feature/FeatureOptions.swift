import Foundation

/// A per-feature setting the user can change.
///
/// Declared in ``FeatureMetadata`` so the settings UI can render a control without the
/// feature supplying any UI code, exactly as it does for the on/off switch.
public struct FeatureOption: Sendable, Identifiable {
  /// Unique within its feature. Part of the persisted key, so never rename one.
  public let id: String
  public let title: String
  public let kind: Kind

  public enum Kind: Sendable {
    /// A number of seconds, chosen from a fixed list.
    ///
    /// Curated choices rather than a free-text field: a mistyped interval on a tweak
    /// that quits apps or clears the clipboard is destructive, and there is no useful
    /// difference between 300 and 301 seconds.
    case duration(default: Int, choices: [Int])

    /// A whole number within a range, such as a volume percentage.
    case number(default: Int, range: ClosedRange<Int>)

    /// A folder on disk.
    case folder(default: URL?)
  }

  public init(id: String, title: String, kind: Kind) {
    self.id = id
    self.title = title
    self.kind = kind
  }
}

/// Reads a feature's option values.
///
/// Mirrors how a tweak reaches its ``TweakStateRecorder``: constructed from the feature
/// ID, so a feature never has to be handed a store.
@MainActor
public struct FeatureOptions {
  private let featureID: FeatureID
  private let defaults: UserDefaults

  public init(featureID: FeatureID, defaults: UserDefaults = .standard) {
    self.featureID = featureID
    self.defaults = defaults
  }

  public func key(_ option: String) -> String {
    "feature.\(featureID.rawValue).option.\(option)"
  }

  /// The stored value, or `fallback` when the user has not chosen one.
  public func integer(_ option: String, default fallback: Int) -> Int {
    guard defaults.object(forKey: key(option)) != nil else {
      return fallback
    }
    return defaults.integer(forKey: key(option))
  }

  public func setInteger(_ value: Int, for option: String) {
    defaults.set(value, forKey: key(option))
  }

  public func url(_ option: String) -> URL? {
    guard let path = defaults.string(forKey: key(option)) else {
      return nil
    }
    return URL(fileURLWithPath: path)
  }

  public func setURL(_ value: URL?, for option: String) {
    guard let value else {
      defaults.removeObject(forKey: key(option))
      return
    }
    defaults.set(value.path, forKey: key(option))
  }

  /// Removes every stored option for this feature, restoring the declared defaults.
  public func reset(_ options: [FeatureOption]) {
    for option in options {
      defaults.removeObject(forKey: key(option.id))
    }
  }
}

public extension FeatureDescribing {
  /// This feature's option values.
  var options: FeatureOptions {
    FeatureOptions(featureID: Self.metadata.id)
  }
}

public extension FeatureOption.Kind {
  /// The value used when the user has not chosen one.
  var defaultInteger: Int? {
    switch self {
    case let .duration(value, _): value
    case let .number(value, _): value
    case .folder: nil
    }
  }
}
