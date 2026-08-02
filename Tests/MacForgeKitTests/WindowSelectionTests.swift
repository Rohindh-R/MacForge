import Foundation
import Testing
@testable import MacForgeKit

/// Covers which windows each action targets.
///
/// Separated from the Accessibility calls so the rules can be checked against a fixed
/// list rather than whatever happens to be open on the machine running the tests.
@MainActor
struct WindowSelectionTests {
  private let windows: [WindowSelection.Candidate] = [
    .init(id: 1, isMinimized: false, ownerPID: 100),
    .init(id: 2, isMinimized: false, ownerPID: 100),
    .init(id: 3, isMinimized: true, ownerPID: 100),
    .init(id: 4, isMinimized: false, ownerPID: 200),
    .init(id: 5, isMinimized: true, ownerPID: 200)
  ]

  @Test func minimizingAllSkipsAlreadyMinimizedWindows() {
    let targets = WindowSelection.toMinimize(from: windows, focusedID: 1, keepingFocused: false)

    // Asking an already-minimised window to minimise is a wasted round trip and, in
    // some apps, restores it instead.
    #expect(Set(targets) == [1, 2, 4])
  }

  @Test func keepingFocusedSparesExactlyOneWindow() {
    let targets = WindowSelection.toMinimize(from: windows, focusedID: 2, keepingFocused: true)

    #expect(Set(targets) == [1, 4])
  }

  @Test func keepingFocusedWithNoFocusMinimizesEverything() {
    let targets = WindowSelection.toMinimize(from: windows, focusedID: nil, keepingFocused: true)

    #expect(Set(targets) == [1, 2, 4])
  }

  @Test func perAppMinimizingIgnoresOtherApps() {
    let targets = WindowSelection.toMinimizeInApp(from: windows, ownerPID: 100, focusedID: 1)

    // Window 4 belongs to another app and must be left alone.
    #expect(Set(targets) == [2])
  }

  @Test func perAppMinimizingSkipsTheFocusedAndTheMinimized() {
    let targets = WindowSelection.toMinimizeInApp(from: windows, ownerPID: 200, focusedID: 4)

    #expect(targets.isEmpty)
  }

  @Test func unminimizingTargetsOnlyMinimizedWindows() {
    let targets = WindowSelection.toUnminimize(from: windows)

    #expect(Set(targets) == [3, 5])
  }

  @Test func anEmptyListYieldsNoTargets() {
    #expect(WindowSelection.toMinimize(from: [], focusedID: nil, keepingFocused: false).isEmpty)
    #expect(WindowSelection.toUnminimize(from: []).isEmpty)
  }

  @Test func everyWindowFeatureDeclaresAccessibility() {
    // A window feature that forgets the permission fails with a raw AX error instead
    // of MacForge's own message, and the coordinator cannot gate it.
    let needsAccessibility: Set<FeatureID> = [
      "WIN-02", "WIN-03", "WIN-04", "WIN-05", "WIN-06", "DOCK-05", "DOCK-06"
    ]
    let registry = MacForge.makeRegistry()

    for id in needsAccessibility {
      let metadata = registry.metadata(for: id)
      #expect(metadata != nil, "\(id) is not registered")
      #expect(
        metadata?.permissions.contains(.accessibility) == true,
        "\(id) drives the Accessibility API but does not declare the permission"
      )
    }
  }

  @Test func hidingDoesNotNeedAccessibility() {
    // Hiding goes through NSRunningApplication, which needs no permission. Declaring
    // one anyway would make the feature look blocked when it is not.
    let registry = MacForge.makeRegistry()

    #expect(registry.metadata(for: "WIN-01")?.permissions.isEmpty == true)
    #expect(registry.metadata(for: "DOCK-07")?.permissions.isEmpty == true)
  }
}
