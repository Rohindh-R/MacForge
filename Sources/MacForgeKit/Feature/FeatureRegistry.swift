import Foundation

/// The catalogue of every feature MacForge ships.
///
/// Features register themselves here at launch. Nothing else in the app hard-codes a
/// feature list, so the settings UI, the menu bar, the hotkey bindings, and the
/// Shortcuts actions all stay in sync by construction.
@MainActor
public final class FeatureRegistry {
  public private(set) var tweaks: [FeatureID: any Tweak] = [:]
  public private(set) var actions: [FeatureID: any FeatureAction] = [:]

  /// Metadata for every registered feature, sorted by category then title.
  public private(set) var allMetadata: [FeatureMetadata] = []

  public init() {}

  /// Registers a tweak.
  ///
  /// - Precondition: no feature with the same ID is already registered. A duplicate ID
  ///   means two features would share persisted state, so this traps rather than
  ///   silently picking a winner.
  public func register(tweak type: any Tweak.Type) {
    let metadata = type.metadata
    precondition(!isRegistered(metadata.id), "Duplicate feature ID: \(metadata.id)")
    tweaks[metadata.id] = type.init()
    insert(metadata)
  }

  /// Registers an action. See ``register(tweak:)`` for the duplicate-ID precondition.
  public func register(action type: any FeatureAction.Type) {
    let metadata = type.metadata
    precondition(!isRegistered(metadata.id), "Duplicate feature ID: \(metadata.id)")
    actions[metadata.id] = type.init()
    insert(metadata)
  }

  public func isRegistered(_ id: FeatureID) -> Bool {
    tweaks[id] != nil || actions[id] != nil
  }

  public func metadata(for id: FeatureID) -> FeatureMetadata? {
    allMetadata.first { $0.id == id }
  }

  /// Features matching a search query and an optional tag filter.
  public func metadata(
    matching query: String = "",
    tag: FeatureTag? = nil
  ) -> [FeatureMetadata] {
    allMetadata.filter { metadata in
      guard metadata.matches(searchQuery: query) else { return false }
      guard let tag else { return true }
      return metadata.tags.contains(tag)
    }
  }

  private func insert(_ metadata: FeatureMetadata) {
    allMetadata.append(metadata)
    allMetadata.sort { lhs, rhs in
      if lhs.category != rhs.category {
        return lhs.category.sortIndex < rhs.category.sortIndex
      }
      return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }
  }
}
