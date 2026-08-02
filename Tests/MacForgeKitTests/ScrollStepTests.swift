import AppKit
import Foundation
import Testing
@testable import MacForgeKit

/// Covers the scroll-to-step conversion.
///
/// A trackpad emits a stream of small deltas rather than notches, so this is what
/// stands between a gentle flick and the volume going from silent to full.
@MainActor
struct ScrollStepTests {
  @Test func smallDeltasAccumulateRatherThanStepping() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    let first = accumulator.add(1)
    let second = accumulator.add(1)

    #expect(first == 0)
    #expect(second == 0)
  }

  @Test func crossingTheThresholdYieldsOneStep() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    _ = accumulator.add(1)
    _ = accumulator.add(1)
    let stepped = accumulator.add(1)

    #expect(stepped == 1)
  }

  @Test func aLargeDeltaYieldsSeveralSteps() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    let steps = accumulator.add(10)

    #expect(steps == 3)
  }

  @Test func theRemainderCarriesIntoTheNextStep() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    _ = accumulator.add(4)
    // One unit was left over, so two more completes the next step rather than three.
    let next = accumulator.add(2)

    #expect(next == 1)
  }

  @Test func negativeDeltasStepDownwards() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    let steps = accumulator.add(-6)

    #expect(steps == -2)
  }

  @Test func directionChangesDoNotCancelSilently() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    _ = accumulator.add(2)
    let reversed = accumulator.add(-5)

    // Two up then five down is three down overall, which is exactly one step.
    #expect(reversed == -1)
  }

  @Test func resetForgetsAPartialStep() {
    var accumulator = ScrollStepAccumulator(threshold: 3)

    _ = accumulator.add(2)
    accumulator.reset()
    let afterReset = accumulator.add(2)

    // Leaving the menu bar mid-gesture must not carry momentum into the next one.
    #expect(afterReset == 0)
  }

  @Test func feedbackSoundsAreAllRealSystemSounds() {
    // A missing sound name plays nothing, which would look like the tweak is broken.
    for name in ShortcutFeedbackSound.sounds {
      #expect(NSSound(named: name) != nil, "\(name) is not a system sound")
    }
  }
}
