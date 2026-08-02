import Foundation
import IOKit.pwr_mgt

/// `UTIL-01` — Stop the Mac sleeping or dimming its display.
///
/// Holds an IOKit power assertion for as long as the tweak is on. The assertion is
/// released on deactivation and when the app exits, so it cannot outlive MacForge and
/// leave the machine permanently awake.
@MainActor
public final class KeepAwake: Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-01",
    title: "Keep the Mac awake",
    blurb: "Stops the display dimming and the system idle-sleeping.",
    category: .utilities,
    tags: [.highlight]
  )

  /// Zero means no assertion is held. IOKit never issues zero as a valid ID.
  private var assertionID: IOPMAssertionID = 0

  public init() {}

  /// Whether an assertion is currently held. Exposed for verification.
  public var isHoldingAssertion: Bool {
    assertionID != 0
  }

  public func activate() throws {
    guard assertionID == 0 else {
      return
    }

    var identifier = IOPMAssertionID(0)
    let status = IOPMAssertionCreateWithName(
      kIOPMAssertionTypeNoDisplaySleep as CFString,
      IOPMAssertionLevel(kIOPMAssertionLevelOn),
      "MacForge is keeping this Mac awake" as CFString,
      &identifier
    )

    guard status == kIOReturnSuccess else {
      throw FeatureError.failed(reason: "Could not keep the Mac awake (IOKit error \(status)).")
    }
    assertionID = identifier
  }

  public func deactivate() {
    guard assertionID != 0 else {
      return
    }
    IOPMAssertionRelease(assertionID)
    assertionID = 0
  }
}
