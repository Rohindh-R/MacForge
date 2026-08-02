// AudioToolbox supplies kAudioHardwareServiceDeviceProperty_VirtualMainVolume, the
// device-independent volume control that maps to whatever the hardware exposes.
import AudioToolbox
import CoreAudio
import Foundation

/// Which side of the audio system a call applies to.
public enum AudioDirection: Sendable {
  case output
  case input

  var scope: AudioObjectPropertyScope {
    switch self {
    case .output: kAudioDevicePropertyScopeOutput
    case .input: kAudioDevicePropertyScopeInput
    }
  }

  var defaultDeviceSelector: AudioObjectPropertySelector {
    switch self {
    case .output: kAudioHardwarePropertyDefaultOutputDevice
    case .input: kAudioHardwarePropertyDefaultInputDevice
    }
  }

  /// Name used in messages shown to the user.
  public var label: String {
    switch self {
    case .output: "output"
    case .input: "input"
    }
  }
}

/// An audio device as CoreAudio sees it.
public struct AudioDevice: Identifiable, Equatable, Sendable {
  public let id: AudioDeviceID
  public let name: String
}

/// A thin wrapper over the CoreAudio hardware API.
///
/// CoreAudio is a C API where every call is a property read or write against an object
/// ID. Confining the address-building and error-checking here keeps the audio features
/// readable.
public enum AudioSystem {
  // MARK: - Devices

  /// The device currently used for the given direction.
  public static func defaultDevice(_ direction: AudioDirection) throws -> AudioDeviceID {
    var address = address(direction.defaultDeviceSelector)
    var deviceID = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)

    let status = AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID
    )
    try check(status, "read the default \(direction.label) device")

    guard deviceID != kAudioObjectUnknown else {
      throw FeatureError.unsupported(reason: "there is no default \(direction.label) device")
    }
    return deviceID
  }

  /// Makes a device the default for its direction.
  public static func setDefaultDevice(
    _ deviceID: AudioDeviceID,
    _ direction: AudioDirection
  ) throws {
    var address = address(direction.defaultDeviceSelector)
    var value = deviceID
    let size = UInt32(MemoryLayout<AudioDeviceID>.size)

    let status = AudioObjectSetPropertyData(
      AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &value
    )
    try check(status, "change the default \(direction.label) device")
  }

  /// Every device that can carry audio in the given direction, in CoreAudio's order.
  ///
  /// Devices with no channels in that direction are excluded — a microphone is not an
  /// output, and cycling onto it would silently drop the audio.
  public static func devices(_ direction: AudioDirection) throws -> [AudioDevice] {
    var address = address(kAudioHardwarePropertyDevices)
    var size = UInt32(0)

    try check(
      AudioObjectGetPropertyDataSize(
        AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size
      ),
      "list audio devices"
    )

    let count = Int(size) / MemoryLayout<AudioDeviceID>.size
    guard count > 0 else { return [] }

    var ids = [AudioDeviceID](repeating: 0, count: count)
    try check(
      AudioObjectGetPropertyData(
        AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids
      ),
      "list audio devices"
    )

    return ids
      .filter { hasChannels($0, direction) }
      .map { AudioDevice(id: $0, name: name(of: $0) ?? "Unknown device") }
  }

  // MARK: - Mute

  /// Whether a device is muted, or `nil` when it does not expose a mute control.
  public static func isMuted(_ deviceID: AudioDeviceID, _ direction: AudioDirection) -> Bool? {
    var address = address(kAudioDevicePropertyMute, direction.scope)
    guard AudioObjectHasProperty(deviceID, &address) else { return nil }

    var muted = UInt32(0)
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted)
    guard status == noErr else { return nil }

    return muted != 0
  }

  /// Mutes or unmutes a device.
  ///
  /// - Throws: ``FeatureError/unsupported(reason:)`` when the device has no settable
  ///   mute control, which is common for aggregate and virtual devices.
  public static func setMuted(
    _ muted: Bool,
    device deviceID: AudioDeviceID,
    _ direction: AudioDirection
  ) throws {
    var address = address(kAudioDevicePropertyMute, direction.scope)

    var settable = DarwinBoolean(false)
    guard AudioObjectHasProperty(deviceID, &address),
          AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr,
          settable.boolValue
    else {
      throw FeatureError.unsupported(
        reason: "this \(direction.label) device has no mute control"
      )
    }

    var value: UInt32 = muted ? 1 : 0
    let size = UInt32(MemoryLayout<UInt32>.size)
    try check(
      AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value),
      "\(muted ? "mute" : "unmute") the \(direction.label) device"
    )
  }

  // MARK: - Volume

  /// The default output device's volume, from 0 to 1.
  public static func outputVolume() throws -> Float {
    let device = try defaultDevice(.output)
    var address = address(
      kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
      AudioDirection.output.scope
    )

    guard AudioObjectHasProperty(device, &address) else {
      throw FeatureError.unsupported(reason: "this output device has no volume control")
    }

    var volume = Float(0)
    var size = UInt32(MemoryLayout<Float>.size)
    try check(
      AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume),
      "read the output volume"
    )
    return volume
  }

  /// Sets the default output device's volume, from 0 to 1.
  public static func setOutputVolume(_ volume: Float) throws {
    let device = try defaultDevice(.output)
    var address = address(
      kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
      AudioDirection.output.scope
    )

    var settable = DarwinBoolean(false)
    guard AudioObjectHasProperty(device, &address),
          AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
          settable.boolValue
    else {
      throw FeatureError.unsupported(reason: "this output device has no volume control")
    }

    var value = min(max(volume, 0), 1)
    let size = UInt32(MemoryLayout<Float>.size)
    try check(
      AudioObjectSetPropertyData(device, &address, 0, nil, size, &value),
      "set the output volume"
    )
  }

  // MARK: - Private

  private static func address(
    _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector,
      mScope: scope,
      mElement: kAudioObjectPropertyElementMain
    )
  }

  private static func hasChannels(_ deviceID: AudioDeviceID, _ direction: AudioDirection) -> Bool {
    var address = address(kAudioDevicePropertyStreamConfiguration, direction.scope)
    var size = UInt32(0)
    guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
          size > 0
    else {
      return false
    }

    let buffer = UnsafeMutableRawPointer.allocate(
      byteCount: Int(size),
      alignment: MemoryLayout<AudioBufferList>.alignment
    )
    defer { buffer.deallocate() }

    guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, buffer) == noErr else {
      return false
    }

    let list = UnsafeMutableAudioBufferListPointer(
      buffer.assumingMemoryBound(to: AudioBufferList.self)
    )
    return list.contains { $0.mNumberChannels > 0 }
  }

  private static func name(of deviceID: AudioDeviceID) -> String? {
    var address = address(kAudioObjectPropertyName)
    var name: CFString = "" as CFString
    var size = UInt32(MemoryLayout<CFString>.size)

    let status = withUnsafeMutablePointer(to: &name) { pointer in
      AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, pointer)
    }
    guard status == noErr else { return nil }

    return name as String
  }

  private static func check(_ status: OSStatus, _ what: String) throws {
    guard status != noErr else { return }
    throw FeatureError.failed(reason: "Could not \(what) (CoreAudio error \(status)).")
  }
}
