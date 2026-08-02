import MacForgeKit
import SwiftUI

/// Contents of the menu bar item.
///
/// Lists every registered action so a new action appears here automatically.
struct MenuBarContent: View {
  let macForge: MacForge
  let openSettings: () -> Void
  let updates: UpdateController

  @State private var lastError: String?

  var body: some View {
    ForEach(actionMetadata) { metadata in
      Button(metadata.title) {
        run(metadata.id)
      }
    }

    if macForge.features.isEnabled(ShortcutsInMenu.metadata.id) {
      Divider()
      Menu("Shortcuts") {
        // Read on each open, so a shortcut added in the Shortcuts app shows up
        // without restarting MacForge.
        let shortcuts = ShortcutsCatalog.allShortcuts()
        if shortcuts.isEmpty {
          Text("No shortcuts found")
        } else {
          ForEach(shortcuts, id: \.self) { name in
            Button(name) { runShortcut(name) }
          }
        }
      }
    }

    if let lastError {
      Divider()
      Text(lastError)
    }

    Divider()

    Button("Reset All Changes") {
      macForge.features.resetAll()
      lastError = nil
    }

    // Hidden rather than disabled on a build with no update key: a permanently greyed
    // item invites people to wonder what they did wrong.
    if updates.isConfigured {
      Button("Check for Updates…") { updates.checkForUpdates() }
        .disabled(!updates.canCheck)
    }

    Button("Settings…") { openSettings() }
      .keyboardShortcut(",", modifiers: .command)

    Button("Quit MacForge") {
      macForge.stop()
      NSApplication.shared.terminate(nil)
    }
    .keyboardShortcut("q", modifiers: .command)
  }

  private var actionMetadata: [FeatureMetadata] {
    let actionIDs = Set(macForge.registry.actions.keys)
    return macForge.registry.allMetadata.filter { actionIDs.contains($0.id) }
  }

  private func runShortcut(_ name: String) {
    do {
      try ShortcutsCatalog.run(name)
      lastError = nil
    } catch {
      lastError = error.localizedDescription
    }
  }

  private func run(_ id: FeatureID) {
    Task {
      do {
        try await macForge.features.perform(id)
        lastError = nil
      } catch {
        lastError = error.localizedDescription
      }
    }
  }
}
