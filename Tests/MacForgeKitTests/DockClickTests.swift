import Foundation
import Testing
@testable import MacForgeKit

/// Covers what a Dock click is interpreted as.
///
/// The rules are pure, so every combination of item state and modifier is checked
/// directly rather than by clicking a real Dock.
@MainActor
struct DockClickTests {
  private func item(
    title: String = "Safari",
    subrole: String = "AXApplicationDockItem",
    running: Bool = true
  ) -> DockItem {
    DockItem(title: title, subrole: subrole, frame: .zero, isRunning: running)
  }

  private func decide(
    _ item: DockItem,
    frontmost: Bool = true,
    middle: Bool = false,
    shift: Bool = false,
    behaviour: DockClickBehaviour = .hideApp
  ) -> DockClickDecision {
    DockClickDecision.decide(
      item: item,
      isFrontmost: frontmost,
      isMiddleClick: middle,
      shiftHeld: shift,
      behaviour: behaviour
    )
  }

  @Test func clickingAnInactiveAppIsLeftToTheDock() {
    // Bringing an app forward is what the Dock already does correctly; intercepting
    // it would break the most common click there is.
    #expect(decide(item(), frontmost: false) == .passThrough)
  }

  @Test func clickingAStoppedAppIsLeftToTheDock() {
    #expect(decide(item(running: false), frontmost: false) == .passThrough)
  }

  @Test(arguments: [
    (DockClickBehaviour.hideApp, DockClickDecision.hideApp),
    (.minimizeWindows, .minimizeWindows),
    (.cycleWindows, .cycleWindows),
  ])
  func clickingTheActiveAppFollowsTheChosenBehaviour(
    behaviour: DockClickBehaviour,
    expected: DockClickDecision
  ) {
    #expect(decide(item(), frontmost: true, behaviour: behaviour) == expected)
  }

  @Test func middleClickQuitsARunningApp() {
    #expect(decide(item(), middle: true) == .quitApp)
  }

  @Test func middleClickOnAStoppedAppDoesNothingSpecial() {
    // There is nothing to quit, and the Dock's own launch behaviour is right.
    #expect(decide(item(running: false), middle: true) == .passThrough)
  }

  @Test func shiftClickOpensANewWindow() {
    #expect(decide(item(), shift: true) == .openNewWindow)
  }

  @Test func shiftClickOnAStoppedAppLaunchesNormally() {
    #expect(decide(item(running: false), frontmost: false, shift: true) == .passThrough)
  }

  @Test func middleClickWinsOverShift() {
    // Both held is ambiguous; quitting is the more deliberate gesture of the two.
    #expect(decide(item(), middle: true, shift: true) == .quitApp)
  }

  @Test func foldersAreRevealedRatherThanOpened() {
    let folder = item(title: "Downloads", subrole: "AXFolderDockItem", running: false)

    #expect(decide(folder) == .revealFolder)
  }

  @Test func spacersAndTrashAreLeftAlone() {
    #expect(decide(item(title: "", subrole: "AXSpacerDockItem", running: false)) == .passThrough)
    #expect(decide(item(title: "Trash", subrole: "AXTrashDockItem", running: false))
      == .passThrough)
  }

  @Test func itemKindsAreClassifiedCorrectly() {
    #expect(item().isApplication)
    #expect(!item().isFolder)
    #expect(item(subrole: "AXFolderDockItem").isFolder)
    #expect(item(subrole: "AXSpacerDockItem").isSpacer)
    #expect(item(subrole: "AXSmallSpacerDockItem").isSpacer)
  }
}
