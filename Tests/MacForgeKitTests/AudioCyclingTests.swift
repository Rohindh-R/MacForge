import CoreAudio
import Testing
@testable import MacForgeKit

/// Covers the device-cycling logic without hardware.
///
/// The machine these were written on has a single output and a single input device, so
/// wrap-around could not be exercised live. Keeping the ordering logic separate from
/// the CoreAudio calls makes it testable anywhere.
@MainActor
struct AudioCyclingTests {
  private let speakers = AudioDevice(id: 1, name: "Speakers")
  private let headphones = AudioDevice(id: 2, name: "Headphones")
  private let display = AudioDevice(id: 3, name: "Display Audio")

  @Test func movesToTheNextDevice() {
    let devices = [speakers, headphones, display]

    #expect(AudioActionSupport.nextDevice(after: 1, in: devices) == headphones)
    #expect(AudioActionSupport.nextDevice(after: 2, in: devices) == display)
  }

  @Test func wrapsAroundAtTheEnd() {
    let devices = [speakers, headphones, display]

    #expect(AudioActionSupport.nextDevice(after: 3, in: devices) == speakers)
  }

  @Test func aFullLapReturnsToTheStart() {
    let devices = [speakers, headphones, display]
    var current = speakers.id

    for _ in devices.indices {
      guard let next = AudioActionSupport.nextDevice(after: current, in: devices) else {
        Issue.record("cycling stopped early")
        return
      }
      current = next.id
    }

    #expect(current == speakers.id)
  }

  @Test func returnsNilWhenThereIsNothingToSwitchTo() {
    #expect(AudioActionSupport.nextDevice(after: 1, in: [speakers]) == nil)
    #expect(AudioActionSupport.nextDevice(after: 1, in: []) == nil)
  }

  @Test func unknownCurrentDeviceStartsFromTheTop() {
    let devices = [speakers, headphones, display]

    // Happens when the active device is unplugged between listing and switching.
    #expect(AudioActionSupport.nextDevice(after: 99, in: devices) == speakers)
  }
}
