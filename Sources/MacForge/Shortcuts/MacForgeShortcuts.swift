import AppIntents
import Foundation
import MacForgeKit

// `AUTO-01` — Exposes MacForge to the Shortcuts app.
//
// The intents are thin: each one resolves a feature or file action from the same
// registries the menu bar and Finder extension read, so a shortcut cannot drift from
// what the rest of the app does.
//
// This also makes MacForge reachable from Raycast, Alfred, and anything else that can
// run a shortcut.

/// One of MacForge's one-shot commands, as a Shortcuts parameter.
struct FeatureActionEntity: AppEntity {
  let id: String
  let title: String

  static var typeDisplayRepresentation: TypeDisplayRepresentation {
    TypeDisplayRepresentation(name: "MacForge Action")
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(title)")
  }

  static var defaultQuery: FeatureActionQuery {
    FeatureActionQuery()
  }
}

struct FeatureActionQuery: EntityQuery {
  @MainActor
  private var available: [FeatureActionEntity] {
    let registry = MacForge.makeRegistry()
    let actionIDs = Set(registry.actions.keys)
    return registry.allMetadata
      .filter { actionIDs.contains($0.id) }
      .map { FeatureActionEntity(id: $0.id.rawValue, title: $0.title) }
  }

  @MainActor
  func entities(for identifiers: [String]) async throws -> [FeatureActionEntity] {
    available.filter { identifiers.contains($0.id) }
  }

  @MainActor
  func suggestedEntities() async throws -> [FeatureActionEntity] {
    available
  }
}

/// Runs one of MacForge's commands.
struct RunMacForgeAction: AppIntent {
  static var title: LocalizedStringResource {
    "Run MacForge Action"
  }

  static var description: IntentDescription {
    IntentDescription("Runs one of MacForge's commands, such as toggling dark mode.")
  }

  /// Actions change the machine, so the result is only meaningful in the foreground.
  static var openAppWhenRun: Bool {
    false
  }

  @Parameter(title: "Action")
  var action: FeatureActionEntity

  @MainActor
  func perform() async throws -> some IntentResult {
    let macForge = MacForge()
    try await macForge.features.perform(FeatureID(rawValue: action.id))
    return .result()
  }
}

/// One of MacForge's file operations, as a Shortcuts parameter.
struct FileActionEntity: AppEntity {
  let id: String
  let title: String

  static var typeDisplayRepresentation: TypeDisplayRepresentation {
    TypeDisplayRepresentation(name: "MacForge File Action")
  }

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(title)")
  }

  static var defaultQuery: FileActionQuery {
    FileActionQuery()
  }
}

struct FileActionQuery: EntityQuery {
  @MainActor
  private var available: [FileActionEntity] {
    FileActionCatalog.shared.actions.map {
      FileActionEntity(id: type(of: $0).id.rawValue, title: type(of: $0).title)
    }
  }

  @MainActor
  func entities(for identifiers: [String]) async throws -> [FileActionEntity] {
    available.filter { identifiers.contains($0.id) }
  }

  @MainActor
  func suggestedEntities() async throws -> [FileActionEntity] {
    available
  }
}

/// Runs a file operation on files supplied by the shortcut.
struct RunMacForgeFileAction: AppIntent {
  static var title: LocalizedStringResource {
    "Run MacForge File Action"
  }

  static var description: IntentDescription {
    IntentDescription("Runs a MacForge file operation, such as copying a path or a checksum.")
  }

  @Parameter(title: "Action")
  var action: FileActionEntity

  @Parameter(title: "Files")
  var files: [IntentFile]

  @MainActor
  func perform() async throws -> some IntentResult & ReturnsValue<String> {
    let urls = files.compactMap(\.fileURL)
    guard !urls.isEmpty else {
      throw FeatureError.failed(reason: "No files were supplied.")
    }

    let message = try await FileActionCatalog.run(
      id: FileActionID(rawValue: action.id),
      on: urls
    )
    // Returning the text lets a shortcut chain the result onward rather than only
    // leaving it on the clipboard.
    return .result(value: message ?? "")
  }
}

/// Undoes every system change MacForge has made.
struct ResetMacForge: AppIntent {
  static var title: LocalizedStringResource {
    "Reset MacForge Changes"
  }

  static var description: IntentDescription {
    IntentDescription("Turns off every tweak and restores the settings they changed.")
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    MacForge().features.resetAll()
    return .result()
  }
}

struct MacForgeShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: RunMacForgeAction(),
      phrases: ["Run \(.applicationName) action"],
      shortTitle: "Run Action",
      systemImageName: "wrench.and.screwdriver"
    )
    AppShortcut(
      intent: RunMacForgeFileAction(),
      phrases: ["Run \(.applicationName) file action"],
      shortTitle: "Run File Action",
      systemImageName: "doc.badge.gearshape"
    )
    AppShortcut(
      intent: ResetMacForge(),
      phrases: ["Reset \(.applicationName)"],
      shortTitle: "Reset Changes",
      systemImageName: "arrow.uturn.backward"
    )
  }
}
