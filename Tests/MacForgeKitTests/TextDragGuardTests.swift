import AppKit
import Testing
@testable import MacForgeKit

/// Deciding whether a drag may start.
///
/// The stakes are lopsided: failing to block a drag costs a stray text clipping, while
/// blocking one wrongly means the mouse can no longer select text. So most of these
/// check that dragging is left alone.
struct TextDragGuardTests {
  @Test func swallowsADragThatBeganOnTheSelection() {
    var guardState = TextDragGuard()

    let press = guardState.decide(.down, landedOnSelection: true)
    let drag = guardState.decide(.dragged, landedOnSelection: true)

    #expect(press == .pass)
    #expect(drag == .swallow)
  }

  /// Selecting text with the mouse is itself a drag, so this is the case that must
  /// never regress.
  @Test func leavesADragThatBeganElsewhereAlone() {
    var guardState = TextDragGuard()

    _ = guardState.decide(.down, landedOnSelection: false)

    #expect(guardState.decide(.dragged, landedOnSelection: false) == .pass)
  }

  @Test func theReleaseAlwaysGoesThrough() {
    var guardState = TextDragGuard()

    _ = guardState.decide(.down, landedOnSelection: true)
    _ = guardState.decide(.dragged, landedOnSelection: true)

    #expect(guardState.decide(.up, landedOnSelection: true) == .pass)
  }

  /// A press inside a selection followed by a press outside it must not keep blocking.
  @Test func aNewPressReplacesTheLastDecision() {
    var guardState = TextDragGuard()

    _ = guardState.decide(.down, landedOnSelection: true)
    _ = guardState.decide(.up, landedOnSelection: true)
    _ = guardState.decide(.down, landedOnSelection: false)

    #expect(guardState.decide(.dragged, landedOnSelection: false) == .pass)
  }

  /// Without the release, a blocked drag would poison every drag after it.
  @Test func releasingClearsTheBlock() {
    var guardState = TextDragGuard()

    _ = guardState.decide(.down, landedOnSelection: true)
    _ = guardState.decide(.up, landedOnSelection: true)

    #expect(guardState.decide(.dragged, landedOnSelection: true) == .pass)
  }

  /// A drag arriving with no press before it — which happens when the tweak is switched
  /// on mid-gesture — must not be blocked.
  @Test func aDragWithNoPressBeforeItIsLeftAlone() {
    var guardState = TextDragGuard()

    #expect(guardState.decide(.dragged, landedOnSelection: true) == .pass)
  }

  /// The Accessibility lookup is the expensive part, so it must only happen on the
  /// press, never on the stream of moved pixels that follows.
  @Test func theSelectionIsOnlyAskedAboutOnce() {
    var guardState = TextDragGuard()
    var asked = 0
    let landed = {
      asked += 1
      return true
    }

    _ = guardState.decide(.down, landedOnSelection: landed())
    _ = guardState.decide(.dragged, landedOnSelection: landed())
    _ = guardState.decide(.dragged, landedOnSelection: landed())
    _ = guardState.decide(.up, landedOnSelection: landed())

    #expect(asked == 1)
  }

  @Test func onlyTheThreeMouseEventsMapToPhases() {
    #expect(DisableTextDragging.phase(of: .leftMouseDown) == .down)
    #expect(DisableTextDragging.phase(of: .leftMouseDragged) == .dragged)
    #expect(DisableTextDragging.phase(of: .leftMouseUp) == .up)
    #expect(DisableTextDragging.phase(of: .rightMouseDown) == nil)
    #expect(DisableTextDragging.phase(of: .keyDown) == nil)
  }
}
