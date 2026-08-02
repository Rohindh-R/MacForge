import Foundation

/// Cross-cutting label used to build filtered views of the feature list.
///
/// These drive the settings UI's filter chips. They are deliberately not a second
/// category axis — a feature keeps exactly one ``FeatureCategory`` and gains any
/// number of tags.
public enum FeatureTag: String, CaseIterable, Sendable, Codable {
  /// Surfaced in the curated "Highlights" view.
  case highlight

  /// Restores a behaviour Windows users expect. Drives the "For Windows switchers" view.
  case windowsSwitcher

  /// Depends on private or undocumented API and may break on a macOS update.
  case fragile

  /// Not yet considered stable.
  case beta

  public var title: String {
    switch self {
    case .highlight: "Highlights"
    case .windowsSwitcher: "For Windows switchers"
    case .fragile: "Fragile"
    case .beta: "Beta"
    }
  }
}
