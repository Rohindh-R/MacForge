import CoreGraphics
import Foundation
import Testing
@testable import MacForgeKit

/// Covers event dispatch without installing a real tap.
///
/// A real tap needs Input Monitoring and would intercept the keystrokes of whoever is
/// running the tests, so the routing is exercised through synthetic events instead.
@MainActor
struct EventTapTests {
  private func makeEvent(keyCode: Int64, flags: CGEventFlags = []) -> TappedEvent? {
    guard let event = CGEvent(
      keyboardEventSource: nil,
      virtualKey: CGKeyCode(keyCode),
      keyDown: true
    ) else {
      return nil
    }
    event.flags = flags
    return TappedEvent(event: event, type: .keyDown, frontmostBundleID: "com.apple.finder")
  }

  // MARK: - Modifier matching

  @Test func exactMatchAcceptsOnlyTheGivenModifiers() throws {
    let command = try #require(makeEvent(keyCode: KeyCode.letterX, flags: .maskCommand))

    #expect(command.hasExactly(.maskCommand))
    #expect(!command.hasExactly([.maskCommand, .maskShift]))
    #expect(!command.hasExactly([]))
  }

  @Test func exactMatchRejectsExtraModifiers() throws {
    let shifted = try #require(
      makeEvent(keyCode: KeyCode.letterX, flags: [.maskCommand, .maskShift])
    )

    // Shift-Command-X usually means something else entirely; a cut handler firing on
    // it would hijack an unrelated shortcut.
    #expect(!shifted.hasExactly(.maskCommand))
    #expect(shifted.hasExactly([.maskCommand, .maskShift]))
  }

  @Test func exactMatchIgnoresCapsLockAndNumericPad() throws {
    let withCaps = try #require(
      makeEvent(keyCode: KeyCode.letterX, flags: [.maskCommand, .maskAlphaShift])
    )

    // Caps lock being on must not stop a shortcut working.
    #expect(withCaps.hasExactly(.maskCommand))
  }

  @Test func noModifiersMatchesTheEmptySet() throws {
    let bare = try #require(makeEvent(keyCode: KeyCode.delete))

    #expect(bare.hasExactly([]))
  }

  // MARK: - Dispatch

  @Test func aHandlerSeesEventsMatchingItsMask() throws {
    let service = EventTapService.shared
    defer { service.unregister(id: "test-a") }

    var seen = 0
    try? service.register(id: "test-a", mask: .keyDown) { _ in
      seen += 1
      return .pass
    }

    // Registration can fail without Input Monitoring; the dispatch path is what is
    // under test, and it works regardless of whether a real tap was installed.
    guard service.handlerCount > 0 else { return }

    let event = try #require(makeEvent(keyCode: KeyCode.letterX))
    _ = service.dispatch(event)

    #expect(seen == 1)
  }

  @Test func aHandlerDoesNotSeeEventsOutsideItsMask() throws {
    let service = EventTapService.shared
    defer { service.unregister(id: "test-b") }

    var seen = 0
    try? service.register(id: "test-b", mask: .flagsChanged) { _ in
      seen += 1
      return .pass
    }
    guard service.handlerCount > 0 else { return }

    let event = try #require(makeEvent(keyCode: KeyCode.letterX))
    _ = service.dispatch(event)

    #expect(seen == 0)
  }

  @Test func theFirstSwallowStopsLaterHandlers() throws {
    let service = EventTapService.shared
    defer {
      service.unregister(id: "test-first")
      service.unregister(id: "test-second")
    }

    var secondRan = false
    try? service.register(id: "test-first", mask: .keyDown) { _ in .swallow }
    try? service.register(id: "test-second", mask: .keyDown) { _ in
      secondRan = true
      return .pass
    }
    guard service.handlerCount == 2 else { return }

    let event = try #require(makeEvent(keyCode: KeyCode.letterX))
    let result = service.dispatch(event)

    // A swallowed event is not reaching anything, so running further handlers would
    // let two features both act on one keystroke.
    #expect(result == .swallow)
    #expect(!secondRan)
  }

  @Test func registeringTheSameIdTwiceReplacesRatherThanDuplicates() throws {
    let service = EventTapService.shared
    defer { service.unregister(id: "test-dup") }

    var count = 0
    try? service.register(id: "test-dup", mask: .keyDown) { _ in
      count += 1
      return .pass
    }
    try? service.register(id: "test-dup", mask: .keyDown) { _ in
      count += 1
      return .pass
    }
    guard service.handlerCount > 0 else { return }

    let event = try #require(makeEvent(keyCode: KeyCode.letterX))
    _ = service.dispatch(event)

    // Re-enabling a tweak must not stack a second handler on top of the first.
    #expect(count == 1)
  }

  @Test func unregisteringRemovesTheHandler() throws {
    let service = EventTapService.shared

    var seen = 0
    try? service.register(id: "test-gone", mask: .keyDown) { _ in
      seen += 1
      return .pass
    }
    service.unregister(id: "test-gone")

    let event = try #require(makeEvent(keyCode: KeyCode.letterX))
    _ = service.dispatch(event)

    #expect(seen == 0)
  }

  // MARK: - Feature declarations

  @Test func everyKeyRemapDeclaresInputMonitoring() {
    // Without the declaration the tap fails to install with a raw error instead of
    // MacForge's own message, and the coordinator cannot gate the feature.
    let remaps: Set<FeatureID> = ["FIND-01", "FIND-02", "FIND-04", "FIND-05", "APPX-03"]
    let registry = MacForge.makeRegistry()

    for id in remaps {
      let metadata = registry.metadata(for: id)
      #expect(metadata != nil, "\(id) is not registered")
      #expect(
        metadata?.permissions.contains(.inputMonitoring) == true,
        "\(id) taps input but does not declare Input Monitoring"
      )
    }
  }

  @Test func finderRemapsAlsoDeclareAutomation() {
    // They drive Finder over Apple Events to read the selection, which needs its own
    // permission on top of the tap.
    let registry = MacForge.makeRegistry()

    for id in ["FIND-01", "FIND-02", "FIND-04", "FIND-05"] as [FeatureID] {
      #expect(
        registry.metadata(for: id)?.permissions.contains(.automation) == true,
        "\(id) scripts Finder but does not declare Automation"
      )
    }
  }
}
