import Foundation

/// Everything the UI and the permission coordinator need to know about a feature
/// without instantiating or activating it.
///
/// The settings UI is generated entirely from these values, so adding a feature
/// requires no UI code.
public struct FeatureMetadata: Sendable, Identifiable {
  public let id: FeatureID
  public let title: String

  /// One sentence describing what the feature does, shown under the title.
  public let blurb: String

  public let category: FeatureCategory
  public let tags: Set<FeatureTag>

  /// Permissions that must be granted before the feature can activate.
  public let permissions: Set<Permission>

  /// Settings the user can change, rendered by the settings UI without any UI code
  /// in the feature itself.
  public let options: [FeatureOption]

  public init(
    id: FeatureID,
    title: String,
    blurb: String,
    category: FeatureCategory,
    tags: Set<FeatureTag> = [],
    permissions: Set<Permission> = [],
    options: [FeatureOption] = []
  ) {
    self.id = id
    self.title = title
    self.blurb = blurb
    self.category = category
    self.tags = tags
    self.permissions = permissions
    self.options = options
  }
}

public extension FeatureMetadata {
  /// Whether this feature matches a free-text search query.
  ///
  /// Matches on title and blurb, case- and diacritic-insensitively.
  func matches(searchQuery query: String) -> Bool {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return true }
    let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
    return title.range(of: query, options: options) != nil
      || blurb.range(of: query, options: options) != nil
  }
}
