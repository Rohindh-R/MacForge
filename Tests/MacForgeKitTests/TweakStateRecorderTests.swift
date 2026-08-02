import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct TweakStateRecorderTests {
  private func makeRecorder(_ defaults: UserDefaults) -> TweakStateRecorder {
    TweakStateRecorder(featureID: "TEST-01", defaults: defaults)
  }

  @Test func nothingIsRecordedInitially() {
    let recorder = makeRecorder(TestDefaults.make())

    #expect(recorder.recorded() == nil)
  }

  @Test func capturesTheSystemValue() {
    let recorder = makeRecorder(TestDefaults.make())

    recorder.captureIfNeeded(.bool(true))

    #expect(recorder.recorded() == .bool(true))
  }

  @Test func capturesUnsetDistinctlyFromFalse() {
    let defaults = TestDefaults.make()
    let unset = TweakStateRecorder(featureID: "A", defaults: defaults)
    let explicitFalse = TweakStateRecorder(featureID: "B", defaults: defaults)

    unset.captureIfNeeded(.unset)
    explicitFalse.captureIfNeeded(.bool(false))

    // Restoring these differs: one removes the key, the other writes false.
    #expect(unset.recorded() == .unset)
    #expect(explicitFalse.recorded() == .bool(false))
    #expect(unset.recorded() != explicitFalse.recorded())
  }

  @Test func doesNotOverwriteAnEarlierCapture() {
    let recorder = makeRecorder(TestDefaults.make())

    recorder.captureIfNeeded(.bool(false))
    // A second activation sees MacForge's own value; it must not be recorded as the
    // original, or the user's real setting is lost.
    recorder.captureIfNeeded(.bool(true))

    #expect(recorder.recorded() == .bool(false))
  }

  @Test func captureSurvivesANewRecorderOverTheSameDefaults() {
    let defaults = TestDefaults.make()
    makeRecorder(defaults).captureIfNeeded(.bool(false))

    // Simulates relaunching: a fresh instance must see the earlier capture.
    #expect(makeRecorder(defaults).recorded() == .bool(false))
  }

  @Test func clearingAllowsAFreshCapture() {
    let defaults = TestDefaults.make()
    let recorder = makeRecorder(defaults)

    recorder.captureIfNeeded(.bool(false))
    recorder.clear()

    #expect(recorder.recorded() == nil)
    recorder.captureIfNeeded(.bool(true))
    #expect(recorder.recorded() == .bool(true))
  }

  @Test func recordersForDifferentFeaturesDoNotCollide() {
    let defaults = TestDefaults.make()
    let first = TweakStateRecorder(featureID: "DOCK-11", defaults: defaults)
    let second = TweakStateRecorder(featureID: "DOCK-13", defaults: defaults)

    first.captureIfNeeded(.bool(true))

    #expect(first.recorded() == .bool(true))
    #expect(second.recorded() == nil)
  }

  // MARK: - Type preservation

  @Test(arguments: [
    PriorValue.unset,
    .bool(true),
    .bool(false),
    .integer(0),
    .integer(14),
    .integer(-3),
    .number(0),
    .number(0.35),
    .number(-1.5),
    .string("Dark"),
    .string(""),
    .string("has:colons:inside"),
    .unsupported,
  ])
  func everyValueRoundTrips(value: PriorValue) {
    let recorder = makeRecorder(TestDefaults.make())

    recorder.captureIfNeeded(value)

    #expect(recorder.recorded() == value)
  }

  @Test func aNumericZeroIsNotConfusedWithFalse() {
    let defaults = TestDefaults.make()
    let numeric = TweakStateRecorder(featureID: "A", defaults: defaults)
    let boolean = TweakStateRecorder(featureID: "B", defaults: defaults)

    // com.apple.dock autohide-delay is a float. Recording it as a boolean would
    // restore a user's 0.35 delay as `true`.
    numeric.captureIfNeeded(.number(0))
    boolean.captureIfNeeded(.bool(false))

    #expect(numeric.recorded() == .number(0))
    #expect(boolean.recorded() == .bool(false))
    #expect(numeric.recorded() != boolean.recorded())
  }

  @Test func anIntegerIsNotConfusedWithAFloat() {
    let defaults = TestDefaults.make()
    let whole = TweakStateRecorder(featureID: "A", defaults: defaults)
    let fractional = TweakStateRecorder(featureID: "B", defaults: defaults)

    // com.apple.dock wvous-br-corner is an integer. Restoring it through a
    // floating-point write retypes the preference from integer to float.
    whole.captureIfNeeded(.integer(14))
    fractional.captureIfNeeded(.number(14))

    #expect(whole.recorded() == .integer(14))
    #expect(fractional.recorded() == .number(14))
    #expect(whole.recorded() != fractional.recorded())
  }

  @Test func rejectsAMalformedRecording() {
    #expect(TweakStateRecorder.decode("nonsense") == nil)
    #expect(TweakStateRecorder.decode("bool:maybe") == nil)
    #expect(TweakStateRecorder.decode("num:abc") == nil)
    #expect(TweakStateRecorder.decode("int:1.5") == nil)
    #expect(TweakStateRecorder.decode("") == nil)
  }
}
