import Foundation
import Testing
@testable import MacForgeKit

/// Covers the confirmation and escape rules.
///
/// Both are fed timestamps rather than real keystrokes, so the timing behaviour can be
/// checked exactly instead of by holding keys and hoping.
@MainActor
struct GuardTweakTests {
  // MARK: - Double tap

  @Test func aSinglePressIsNotEnough() {
    var guardState = ShortcutGuard(style: .doubleTap, window: 0.4)

    let first = guardState.allows(pressAt: 0)
    #expect(!first)
  }

  @Test func twoQuickPressesConfirm() {
    var guardState = ShortcutGuard(style: .doubleTap, window: 0.4)

    let first = guardState.allows(pressAt: 0)
    let second = guardState.allows(pressAt: 0.2)
    #expect(!first)
    #expect(second)
  }

  @Test func aSlowSecondPressStartsOver() {
    var guardState = ShortcutGuard(style: .doubleTap, window: 0.4)

    let first = guardState.allows(pressAt: 0)
    // Well outside the window: this is a fresh first press, not a confirmation.
    let stale = guardState.allows(pressAt: 5)
    // And the one after it confirms, proving the state advanced rather than jammed.
    let confirmed = guardState.allows(pressAt: 5.2)

    #expect(!first)
    #expect(!stale)
    #expect(confirmed)
  }

  @Test func pressesExactlyAtTheWindowEdgeConfirm() {
    var guardState = ShortcutGuard(style: .doubleTap, window: 0.4)

    _ = guardState.allows(pressAt: 0)
    let atEdge = guardState.allows(pressAt: 0.4)
    #expect(atEdge)
  }

  @Test func resetForgetsAPartialConfirmation() {
    var guardState = ShortcutGuard(style: .doubleTap, window: 0.4)

    _ = guardState.allows(pressAt: 0)
    guardState.reset()

    // After a reset the next press is a first press again.
    let afterReset = guardState.allows(pressAt: 0.1)
    #expect(!afterReset)
  }

  // MARK: - Press and hold

  @Test func aBriefPressDoesNotConfirm() {
    var guardState = ShortcutGuard(style: .pressAndHold, window: 0.4)

    let start = guardState.allows(pressAt: 0)
    let brief = guardState.allows(pressAt: 0.2)
    #expect(!start)
    #expect(!brief)
  }

  @Test func holdingLongEnoughConfirms() {
    var guardState = ShortcutGuard(style: .pressAndHold, window: 0.4)

    let start = guardState.allows(pressAt: 0)
    let held = guardState.allows(pressAt: 0.5)
    #expect(!start)
    #expect(held)
  }

  @Test func releasingCancelsTheHold() {
    var guardState = ShortcutGuard(style: .pressAndHold, window: 0.4)

    _ = guardState.allows(pressAt: 0)
    guardState.release()

    // Letting go and pressing again must restart the clock, or a series of taps
    // would eventually add up to a hold.
    let afterRelease = guardState.allows(pressAt: 0.5)
    #expect(!afterRelease)
  }

  // MARK: - Escape sequence

  @Test func sixPressesInTheWindowEscape() {
    var detector = EscapeSequenceDetector(window: 3)
    var escaped = false

    for index in 0 ..< 6 {
      escaped = detector.record(pressAt: Double(index) * 0.2)
    }

    #expect(escaped)
  }

  @Test func fivePressesDoNotEscape() {
    var detector = EscapeSequenceDetector(window: 3)
    var escaped = false

    for index in 0 ..< 5 {
      escaped = detector.record(pressAt: Double(index) * 0.2)
    }

    #expect(!escaped)
  }

  @Test func pressesSpreadOverTooLongDoNotAccumulate() {
    var detector = EscapeSequenceDetector(window: 3)
    var escaped = false

    // One press every two seconds: six of them, but never six inside one window.
    for index in 0 ..< 6 {
      escaped = detector.record(pressAt: Double(index) * 2)
    }

    #expect(!escaped)
  }

  @Test func escapingClearsTheCountSoItCannotFireTwice() {
    var detector = EscapeSequenceDetector(window: 3)

    for index in 0 ..< 6 {
      _ = detector.record(pressAt: Double(index) * 0.1)
    }

    // A seventh press must not immediately escape again.
    let seventh = detector.record(pressAt: 0.7)
    #expect(!seventh)
  }

  @Test func theEscapeSequenceIsLongEnoughToBeDeliberate() {
    // The whole point of Cat Mode is surviving a cat on the keyboard; a two-press
    // escape would defeat it.
    #expect(EscapeSequenceDetector.requiredPresses >= 5)
  }

  // MARK: - Declarations

  @Test func everyTapBasedTweakDeclaresInputMonitoring() {
    let tapping: Set<FeatureID> = [
      "APP-03", "APP-10", "WIN-07", "KEY-01", "MEDIA-05", "UTIL-02", "UTIL-03"
    ]
    let registry = MacForge.makeRegistry()

    for id in tapping {
      #expect(
        registry.metadata(for: id)?.permissions.contains(.inputMonitoring) == true,
        "\(id) taps input but does not declare Input Monitoring"
      )
    }
  }

  @Test func hyperKeyUsesAllFourModifiers() {
    // A "hyper" key with fewer modifiers would collide with ordinary shortcuts,
    // which is the entire reason for using all four.
    #expect(HyperKey.hyperFlags.contains(.maskControl))
    #expect(HyperKey.hyperFlags.contains(.maskAlternate))
    #expect(HyperKey.hyperFlags.contains(.maskShift))
    #expect(HyperKey.hyperFlags.contains(.maskCommand))
  }
}

@MainActor
struct MediaKeyDecoderTests {
  /// Builds the packed field macOS uses for a media key event.
  private func packed(key: MediaKey, isDown: Bool) -> Int {
    let state = isDown ? 0x0A : 0x0B
    return (Int(key.rawValue) << 16) | (state << 8)
  }

  @Test(arguments: MediaKey.allCases)
  func decodesEveryKeyOnPress(key: MediaKey) {
    let decoded = MediaKeyDecoder.decode(data1: packed(key: key, isDown: true))

    #expect(decoded?.key == key)
    #expect(decoded?.isDown == true)
  }

  @Test func decodesTheReleaseState() {
    let decoded = MediaKeyDecoder.decode(data1: packed(key: .playPause, isDown: false))

    // Press and release both arrive; acting on both would fire every command twice.
    #expect(decoded?.isDown == false)
  }

  @Test func ignoresKeysItDoesNotHandle() {
    // Brightness and other system keys share the same event type.
    #expect(MediaKeyDecoder.decode(data1: (2 << 16) | (0x0A << 8)) == nil)
  }

  @Test func everyTargetNamesARealBundleIdentifier() {
    for target in MediaTarget.allCases {
      #expect(target.bundleID.hasPrefix("com."), "\(target) has a suspicious identifier")
      #expect(!target.title.isEmpty)
    }
  }

  @Test func onlyVolumeAndBrightnessAreFineSteppable() {
    // Play/Pause has no quarter step, and adding modifiers to it would change what
    // the key means rather than how far it moves.
    #expect(PreciseMediaKeys.fineSteppable.isDisjoint(
      with: Set(MediaKey.allCases.map(\.rawValue))
    ))
  }
}
