import Foundation
import Testing
@testable import MacForgeKit

/// Covers reading macOS's own shortcut assignments.
@MainActor
struct ShortcutInspectorTests {
  @Test func rendersModifiersInTheOrderMacOSDoes() {
    // ⌃⌥⇧⌘ is the conventional order; any other would look wrong beside a real menu.
    let all = 0x40000 | 0x80000 | 0x20000 | 0x100000
    #expect(SystemShortcuts.describe(keyCode: 49, modifiers: all) == "⌃⌥⇧⌘Space")
  }

  @Test func rendersSingleModifiers() {
    #expect(SystemShortcuts.describe(keyCode: 49, modifiers: 0x100000) == "⌘Space")
    #expect(SystemShortcuts.describe(keyCode: 8, modifiers: 0x40000) == "⌃C")
  }

  @Test func rendersNamedKeys() {
    #expect(SystemShortcuts.describe(keyCode: 36, modifiers: 0) == "↩")
    #expect(SystemShortcuts.describe(keyCode: 53, modifiers: 0) == "⎋")
    #expect(SystemShortcuts.describe(keyCode: 123, modifiers: 0) == "←")
  }

  @Test func fallsBackToTheCodeForUnknownKeys() {
    // Reporting the number is more useful than hiding the shortcut entirely.
    #expect(SystemShortcuts.describe(keyCode: 999, modifiers: 0) == "key 999")
  }

  @Test func readsTheRealSystemShortcuts() {
    let shortcuts = SystemShortcuts.all()

    // Every Mac has some assigned; an empty list would mean the parsing broke.
    #expect(!shortcuts.isEmpty)
    #expect(shortcuts.allSatisfy { !$0.name.isEmpty })
  }

  @Test func namesTheWellKnownOnes() {
    let known = SystemShortcuts.all().filter { SystemShortcuts.names[$0.identifier] != nil }

    for shortcut in known {
      // A named shortcut must not fall back to the numeric description.
      #expect(!shortcut.name.hasPrefix("System shortcut "))
    }
  }

  @Test func unassignedShortcutsSaySoRatherThanRenderingGarbage() {
    let unassigned = SystemShortcut(
      identifier: 1, name: "Test", isEnabled: false, keyCode: nil, modifiers: nil
    )

    #expect(unassigned.displayString == "unassigned")
  }

  @Test func sortedByIdentifierForStableOutput() {
    let identifiers = SystemShortcuts.all().map(\.identifier)

    #expect(identifiers == identifiers.sorted())
  }

  @Test func findsAtLeastOneBrowser() {
    // The Mac running the tests has a browser; zero would mean the lookup broke.
    #expect(!SetDefaultBrowser.availableBrowsers().isEmpty)
    #expect(SetDefaultBrowser.currentBrowser() != nil)
  }
}
