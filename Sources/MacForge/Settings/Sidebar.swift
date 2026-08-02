import MacForgeKit
import SwiftUI

/// What the sidebar can be showing.
///
/// Tags and categories sit in one list because they are the same thing to the user —
/// a way of narrowing 197 features down to the handful they came here for.
enum FeatureSection: Hashable {
  case highlights
  case enabled
  case all
  case tag(FeatureTag)
  case category(FeatureCategory)

  var title: String {
    switch self {
    case .highlights: "Highlights"
    case .enabled: "Turned On"
    case .all: "All Features"
    case let .tag(tag): tag.title
    case let .category(category): category.title
    }
  }

  var symbol: String {
    switch self {
    case .highlights: "sparkles"
    case .enabled: "checkmark.circle"
    case .all: "square.grid.2x2"
    case let .tag(tag): tag.symbol
    case let .category(category): category.symbol
    }
  }

  /// Whether a feature belongs in this section.
  func contains(_ metadata: FeatureMetadata, isEnabled: (FeatureID) -> Bool) -> Bool {
    switch self {
    case .highlights: metadata.tags.contains(.highlight)
    case .enabled: isEnabled(metadata.id)
    case .all: true
    case let .tag(tag): metadata.tags.contains(tag)
    case let .category(category): metadata.category == category
    }
  }
}

/// The list down the left-hand side.
struct Sidebar: View {
  @Binding var selection: FeatureSection
  let count: (FeatureSection) -> Int

  /// Tags worth navigating by. Fragile and beta describe a feature rather than
  /// gathering a useful set of them, so they stay out of the sidebar and appear as
  /// badges on the features themselves.
  private let tags: [FeatureTag] = [.windowsSwitcher]

  var body: some View {
    List(selection: $selection) {
      Section {
        row(.highlights)
        row(.enabled)
        row(.all)
        ForEach(tags, id: \.self) { row(.tag($0)) }
      }

      Section("Categories") {
        ForEach(FeatureCategory.allCases, id: \.self) { category in
          row(.category(category))
        }
      }
    }
    .listStyle(.sidebar)
    .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
  }

  private func row(_ section: FeatureSection) -> some View {
    Label {
      HStack {
        Text(section.title)
        Spacer()
        Text("\(count(section))")
          .font(.caption)
          .monospacedDigit()
          .foregroundStyle(.tertiary)
      }
    } icon: {
      Image(systemName: section.symbol)
    }
    .tag(section)
  }
}
