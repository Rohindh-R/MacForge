import CoreAudio
import Foundation

/// Shared behaviour for the mute and device-cycling actions.
@MainActor
enum AudioActionSupport {
  static func toggleMute(_ direction: AudioDirection) throws {
    let device = try AudioSystem.defaultDevice(direction)
    guard let muted = AudioSystem.isMuted(device, direction) else {
      throw FeatureError.unsupported(
        reason: "the current \(direction.label) device has no mute control"
      )
    }
    try AudioSystem.setMuted(!muted, device: device, direction)
  }

  /// The device to switch to next, wrapping at the end of the list.
  ///
  /// Separated from the CoreAudio calls so the wrap-around and unknown-device cases can
  /// be tested on a machine with only one audio device.
  ///
  /// - Returns: `nil` when there is nothing to switch to.
  static func nextDevice(after current: AudioDeviceID, in devices: [AudioDevice]) -> AudioDevice? {
    guard devices.count > 1 else {
      return nil
    }
    // A current device that is not in the list means starting from the top rather
    // than failing; this happens when a device is unplugged mid-cycle.
    let index = devices.firstIndex { $0.id == current } ?? devices.count - 1
    return devices[(index + 1) % devices.count]
  }

  /// Moves to the next device in CoreAudio's ordering, wrapping at the end.
  static func cycleDevice(_ direction: AudioDirection) throws {
    let devices = try AudioSystem.devices(direction)
    let current = try AudioSystem.defaultDevice(direction)

    guard let next = nextDevice(after: current, in: devices) else {
      throw FeatureError.unsupported(
        reason: "there is only one \(direction.label) device to choose from"
      )
    }

    try AudioSystem.setDefaultDevice(next.id, direction)
  }
}

/// `TOG-10` — Mute or unmute the sound output.
@MainActor
public final class ToggleMuteOutput: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-10",
    title: "Toggle mute",
    blurb: "Mutes or unmutes the current sound output device.",
    category: .systemToggles,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    try AudioActionSupport.toggleMute(.output)
  }
}

/// `TOG-11` — Mute or unmute the microphone.
@MainActor
public final class ToggleMuteMicrophone: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "TOG-11",
    title: "Toggle microphone mute",
    blurb: "Mutes or unmutes the current input device.",
    category: .systemToggles,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    try AudioActionSupport.toggleMute(.input)
  }
}

/// `MEDIA-07` — Switch to the next sound output device.
@MainActor
public final class CycleAudioOutput: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "MEDIA-07",
    title: "Cycle sound output",
    blurb: "Switches to the next available output device.",
    category: .media
  )

  public init() {}

  public func perform() async throws {
    try AudioActionSupport.cycleDevice(.output)
  }
}

/// `MEDIA-08` — Switch to the next sound input device.
@MainActor
public final class CycleAudioInput: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "MEDIA-08",
    title: "Cycle sound input",
    blurb: "Switches to the next available input device.",
    category: .media
  )

  public init() {}

  public func perform() async throws {
    try AudioActionSupport.cycleDevice(.input)
  }
}
