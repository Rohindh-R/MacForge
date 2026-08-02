import Testing
@testable import MacForgeKit

/// Covers the volume ceiling without changing the volume of the test machine.
@MainActor
struct LimitVolumeTests {
  @Test func lowersAVolumeAboveTheCap() {
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.8, limit: 40) == 0.4)
  }

  @Test func leavesAVolumeBelowTheCapAlone() {
    // A ceiling, not a target: a deliberately quiet Mac must not be turned up.
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.1, limit: 40) == nil)
  }

  @Test func leavesAVolumeExactlyAtTheCapAlone() {
    // Writing the same value would be a pointless hardware call on every wake.
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.4, limit: 40) == nil)
  }

  @Test func aCapOfZeroSilencesAnythingAudible() {
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.01, limit: 0) == 0)
    #expect(LimitVolumeOnWake.cappedVolume(current: 0, limit: 0) == nil)
  }

  @Test func aCapOfOneHundredNeverLowers() {
    #expect(LimitVolumeOnWake.cappedVolume(current: 1, limit: 100) == nil)
  }

  @Test func outOfRangeCapsAreClamped() {
    // The stepper is bounded, but a hand-edited preference is not.
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.5, limit: 500) == nil)
    #expect(LimitVolumeOnWake.cappedVolume(current: 0.5, limit: -20) == 0)
  }
}
