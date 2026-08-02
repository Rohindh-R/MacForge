import MacForgeKit
import SwiftUI

/// The main window.
///
/// Generated entirely from ``FeatureRegistry`` metadata, so a newly registered feature
/// appears here without any change to this file.
struct FeatureListView: View {
  let macForge: MacForge

  @State private var section: FeatureSection = .highlights
  @State private var searchQuery = ""
  @State private var lastError: String?
  @State private var prompter = PermissionPrompter()

  var body: some View {
    NavigationSplitView {
      Sidebar(selection: $section, count: count)
    } detail: {
      detail
    }
    .frame(minWidth: 860, minHeight: 560)
    .searchable(text: $searchQuery, placement: .toolbar, prompt: "Search features")
  }

  private var detail: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 22) {
        // Split by kind rather than listed together. A switch and a Run button are
        // different promises — one changes how the Mac behaves until you say
        // otherwise, the other happens once — and a single list of both left people
        // guessing which they were looking at.
        ForEach(groups) { group in
          VStack(alignment: .leading, spacing: 10) {
            if groups.count > 1 {
              VStack(alignment: .leading, spacing: 1) {
                Text(group.title)
                  .font(.subheadline.weight(.semibold))
                Text(group.explanation)
                  .font(.callout)
                  .foregroundStyle(.secondary)
              }
              .padding(.leading, 2)
            }
            ForEach(group.features) { metadata in
              FeatureCard(
                macForge: macForge,
                metadata: metadata,
                prompter: prompter,
                showsCategoryIcon: mixesCategories,
                onRun: run
              )
            }
          }
        }
      }
      .padding(20)
      // Cards read badly at full width on a wide display; a measured column keeps the
      // toggle near the text it belongs to.
      .frame(maxWidth: 760, alignment: .leading)
      .frame(maxWidth: .infinity, alignment: .center)
    }
    .background(.background)
    .overlay {
      if visible.isEmpty {
        empty
      }
    }
    .navigationTitle(isSearching ? "Search" : section.title)
    .navigationSubtitle(subtitle)
    .toolbar { toolbar }
    .alert(
      "That did not work",
      isPresented: Binding(get: { lastError != nil }, set: {
        if !$0 {
          lastError = nil
        }
      })
    ) {
      Button("OK") { lastError = nil }
    } message: {
      Text(lastError ?? "")
    }
  }

  private var empty: some View {
    ContentUnavailableView(
      searchQuery.isEmpty ? "Nothing here yet" : "No matches",
      systemImage: searchQuery.isEmpty ? "square.dashed" : "magnifyingglass",
      description: Text(
        searchQuery.isEmpty
          ? "Turn something on and it will show up here."
          : "No feature matches “\(searchQuery)”."
      )
    )
  }

  @ToolbarContentBuilder
  private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button("Reset All Changes", systemImage: "arrow.uturn.backward") {
        macForge.features.resetAll()
      }
      .help("Turns off every feature and puts back every setting MacForge changed.")
    }
  }

  private var isSearching: Bool {
    !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
  }

  private var subtitle: String {
    let total = visible.count
    if isSearching {
      return total == 1 ? "1 match" : "\(total) matches"
    }
    let on = visible.filter { macForge.features.isEnabled($0.id) }.count
    let noun = total == 1 ? "feature" : "features"
    return on > 0 ? "\(total) \(noun) · \(on) on" : "\(total) \(noun)"
  }

  /// One of the two kinds of thing in the list.
  struct FeatureGroup: Identifiable {
    let title: String
    let explanation: String
    let features: [FeatureMetadata]

    var id: String {
      title
    }
  }

  /// The visible features, split by kind.
  private var groups: [FeatureGroup] {
    let shown = visible
    let actionIDs = Set(macForge.registry.actions.keys)
    let tweaks = shown.filter { !actionIDs.contains($0.id) }
    let commands = shown.filter { actionIDs.contains($0.id) }

    var groups: [FeatureGroup] = []
    if !tweaks.isEmpty {
      groups.append(FeatureGroup(
        title: "Behaviours",
        explanation: "Switch one on and it stays on, until you switch it off.",
        features: tweaks
      ))
    }
    if !commands.isEmpty {
      groups.append(FeatureGroup(
        title: "Commands",
        explanation: "Run once, or give one a keyboard shortcut.",
        features: commands
      ))
    }
    return groups
  }

  /// Whether what is on screen spans more than one category.
  ///
  /// A search crosses categories whatever is selected in the sidebar, so it counts too.
  private var mixesCategories: Bool {
    if case .category = section, searchQuery.isEmpty {
      return false
    }
    return true
  }

  private var visible: [FeatureMetadata] {
    let matches = macForge.registry.metadata(matching: searchQuery, tag: nil)
    // A search looks everywhere. Narrowing it to the selected category means typing
    // "dock" while Keyboard is selected answers "no matches" when there are eight, and
    // leaves the user to work out that they had to change the sidebar first.
    guard searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
      return matches
    }
    return matches.filter { section.contains($0, isEnabled: macForge.features.isEnabled) }
  }

  /// How many features a sidebar entry holds, ignoring the search.
  ///
  /// Ignoring it on purpose: a count that fell to zero as you typed would make the
  /// sidebar look like the features had gone away.
  private func count(_ section: FeatureSection) -> Int {
    macForge.registry.allMetadata
      .filter { section.contains($0, isEnabled: macForge.features.isEnabled) }
      .count
  }

  private func run(_ id: FeatureID) {
    Task {
      do {
        try await macForge.features.perform(id)
        lastError = nil
      } catch let error as FeatureError {
        // An action that needs a permission asks for it rather than reporting a dead
        // end, which is the same bargain the toggles make.
        if case let .missingPermission(permission) = error {
          prompter.request(permission, then: macForge.features)
        }
        lastError = error.localizedDescription
      } catch {
        lastError = error.localizedDescription
      }
    }
  }
}
