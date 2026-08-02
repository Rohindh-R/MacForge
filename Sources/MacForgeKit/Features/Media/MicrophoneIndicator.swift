import CoreAudio
import Foundation
import Observation

/// `MEDIA-06` — Show whether the microphone is muted in the menu bar.
///
/// Publishes the current mute state; the menu bar item observes it and picks its icon
/// accordingly. Polling is used because a device's mute property has no listener that
/// survives the default input device changing underneath it.
@MainActor
@Observable
public final class MicrophoneIndicator: Tweak {
  public static let metadata = FeatureMetadata(
    id: "MEDIA-06",
    title: "Show microphone mute state",
    blurb: "Changes the menu bar icon while your microphone is muted.",
    category: .media,
    tags: [.highlight]
  )

  /// The shared instance the menu bar reads.
  ///
  /// A single instance rather than the registry's copy, because the menu needs to
  /// observe the state without reaching into the registry for a concrete type.
  public static let shared = MicrophoneIndicator()

  /// Whether the current input device is muted, or `nil` when it has no mute control.
  public private(set) var isMuted: Bool?

  /// Whether the tweak is running, so the menu bar knows to show anything at all.
  public private(set) var isWatching = false

  @ObservationIgnored
  private var timer: Timer?

  public init() {}

  public func activate() throws {
    guard timer == nil else {
      return
    }

    refresh()
    let timer = Timer(timeInterval: 2, repeats: true) { _ in
      MainActor.assumeIsolated { Self.shared.refresh() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    Self.shared.isWatching = true
    Self.shared.refresh()
  }

  public func deactivate() {
    timer?.invalidate()
    timer = nil
    Self.shared.isWatching = false
    Self.shared.isMuted = nil
  }

  func refresh() {
    guard let device = try? AudioSystem.defaultDevice(.input) else {
      isMuted = nil
      return
    }
    isMuted = AudioSystem.isMuted(device, .input)
  }

  /// The menu bar symbol for a given state.
  ///
  /// Kept separate from the view so the mapping can be checked directly.
  public static func symbolName(isWatching: Bool, isMuted: Bool?) -> String {
    guard isWatching, let isMuted else {
      return "wrench.and.screwdriver"
    }
    return isMuted ? "mic.slash.fill" : "mic.fill"
  }
}
