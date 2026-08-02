import Foundation
import Testing
@testable import MacForgeKit

/// Covers the private-API boundary.
///
/// Nothing here asserts a private symbol exists — that would fail the suite on a macOS
/// version where Apple removed it, which is exactly the outcome these features are
/// designed to survive. What is asserted is that a missing symbol degrades to
/// "unsupported" rather than crashing, and that the parsing is right.
@MainActor
struct PrivateAPITests {
  @Test func availabilityChecksNeverCrash() {
    // Each of these resolves a symbol at runtime; the value is whatever this machine
    // supports, and the point is that asking is always safe.
    _ = PrivateDisplayAPI.grayscaleSupported
    _ = PrivateDisplayAPI.nightShiftSupported
    _ = PrivateDisplayAPI.trueToneSupported
  }

  @Test func readingStateNeverCrashes() {
    _ = PrivateDisplayAPI.isGrayscaleEnabled()
    _ = PrivateDisplayAPI.isTrueToneEnabled()
  }

  @Test func fragileFeaturesAreTaggedAsSuch() {
    // The tag drives a filter in the settings UI, so someone who wants nothing that
    // can break on a macOS update can see which those are.
    let fragile: Set<FeatureID> = [
      "TOG-02", "TOG-03", "TOG-05", "UTIL-16", "UTIL-26", "UTIL-28"
    ]
    let registry = MacForge.makeRegistry()

    for id in fragile {
      #expect(
        registry.metadata(for: id)?.tags.contains(.fragile) == true,
        "\(id) depends on private API but is not tagged fragile"
      )
    }
  }

  @Test func lowPowerModeIsNotTaggedFragile() {
    // It goes through pmset, which is a documented tool, so tagging it fragile would
    // overstate the risk.
    #expect(MacForge.makeRegistry().metadata(for: "TOG-04")?.tags.contains(.fragile) != true)
  }

  // MARK: - pmset parsing

  @Test func readsLowPowerModeFromRealOutput() {
    let output = """
     System-wide power settings:
     Currently in use:
     standbydelayhigh     86400
     powernap             1
     lowpowermode         1
     networkoversleep     0
    """

    #expect(ToggleLowPowerMode.parseLowPowerMode(output) == true)
  }

  @Test func readsLowPowerModeWhenOff() {
    #expect(ToggleLowPowerMode.parseLowPowerMode(" lowpowermode         0") == false)
  }

  @Test func doesNotMatchASimilarlyNamedSetting() {
    // A loose substring search would match this line and report the wrong state.
    let output = " lowpowermodepending     1\n highpowermode     1"

    #expect(ToggleLowPowerMode.parseLowPowerMode(output) == nil)
  }

  @Test func reportsNothingWhenTheSettingIsAbsent() {
    #expect(ToggleLowPowerMode.parseLowPowerMode("powernap 1") == nil)
    #expect(ToggleLowPowerMode.parseLowPowerMode("") == nil)
  }
}
