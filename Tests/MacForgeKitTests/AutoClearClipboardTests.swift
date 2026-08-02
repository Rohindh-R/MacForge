import AppKit
import Testing
@testable import MacForgeKit

/// Drives the idle logic directly rather than waiting in real time.
///
/// These touch the real pasteboard, so each test puts back what it found.
@MainActor
struct AutoClearClipboardTests {
  private func withPreservedPasteboard(_ body: () -> Void) {
    let saved = NSPasteboard.general.string(forType: .string)
    defer {
      NSPasteboard.general.clearContents()
      if let saved {
        NSPasteboard.general.setString(saved, forType: .string)
      }
    }
    body()
  }

  @Test func clearsOnlyAfterTheIntervalHasPassed() {
    withPreservedPasteboard {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString("secret", forType: .string)

      let tweak = AutoClearClipboard()
      tweak.options.setInteger(60, for: AutoClearClipboard.intervalOption)

      // First tick observes the new content and starts counting.
      tweak.tick(now: 30)
      #expect(NSPasteboard.general.string(forType: .string) == "secret")

      tweak.tick(now: 30)
      #expect(NSPasteboard.general.string(forType: .string) == "secret")

      tweak.tick(now: 30)
      #expect(NSPasteboard.general.string(forType: .string) == nil)
    }
  }

  @Test func copyingSomethingNewRestartsTheCountdown() {
    withPreservedPasteboard {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString("first", forType: .string)

      let tweak = AutoClearClipboard()
      tweak.options.setInteger(60, for: AutoClearClipboard.intervalOption)
      tweak.tick(now: 30)
      tweak.tick(now: 30)

      // Something copied just before the deadline must not be taken away.
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString("second", forType: .string)
      tweak.tick(now: 30)

      #expect(NSPasteboard.general.string(forType: .string) == "second")
    }
  }

  @Test func anEmptyClipboardIsLeftAlone() {
    withPreservedPasteboard {
      NSPasteboard.general.clearContents()

      let tweak = AutoClearClipboard()
      tweak.options.setInteger(1, for: AutoClearClipboard.intervalOption)
      tweak.tick(now: 10)
      tweak.tick(now: 10)

      // Clearing an empty clipboard would bump the change count and loop forever.
      #expect(NSPasteboard.general.string(forType: .string) == nil)
    }
  }

  @Test func deactivatingStopsTheTimer() throws {
    let tweak = AutoClearClipboard()
    try tweak.activate()
    tweak.deactivate()
    // Deactivating twice must be safe.
    tweak.deactivate()
  }
}
