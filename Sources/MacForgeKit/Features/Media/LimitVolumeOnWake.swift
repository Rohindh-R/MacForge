import AppKit
import CoreAudio
import Foundation

/// `MEDIA-11` — Cap the output volume after waking or unlocking.
///
/// A Mac that was left loud will play at that volume the moment it wakes, which is the
/// wrong outcome in a meeting or a quiet room. This lowers the volume only when it is
/// above the cap, so a deliberately quiet setting is left alone.
@MainActor
public final class LimitVolumeOnWake: Tweak {
  static let limitOption = "limit"

  public static let metadata = FeatureMetadata(
    id: "MEDIA-11",
    title: "Limit volume after waking",
    blurb: "Turns the volume down on wake if it was left above your chosen level.",
    category: .media,
    options: [
      FeatureOption(
        id: limitOption,
        title: "Maximum volume",
        kind: .number(default: 40, range: 0 ... 100)
      )
    ]
  )

  private var observers: [NSObjectProtocol] = []

  public init() {}

  private var limit: Int {
    options.integer(Self.limitOption, default: 40)
  }

  public func activate() throws {
    guard observers.isEmpty else {
      return
    }

    observers.append(
      NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.didWakeNotification,
        object: nil,
        queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated { self?.applyLimit() }
      }
    )

    observers.append(
      DistributedNotificationCenter.default().addObserver(
        forName: Notification.Name("com.apple.screenIsUnlocked"),
        object: nil,
        queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated { self?.applyLimit() }
      }
    )
  }

  public func deactivate() {
    for observer in observers {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
      DistributedNotificationCenter.default().removeObserver(observer)
    }
    observers.removeAll()
  }

  /// Lowers the volume to the cap if it is currently above it.
  func applyLimit() {
    guard let current = try? AudioSystem.outputVolume(),
          let target = Self.cappedVolume(current: current, limit: limit)
    else {
      return
    }
    try? AudioSystem.setOutputVolume(target)
  }

  /// The volume to apply, or `nil` to leave it alone.
  ///
  /// Separated from the CoreAudio calls so the threshold behaviour can be tested
  /// without changing the volume of the machine running the tests.
  ///
  /// - Returns: The cap when the current volume exceeds it, otherwise `nil`. A volume
  ///   already at or below the cap is never raised — the feature is a ceiling, not a
  ///   target.
  static func cappedVolume(current: Float, limit: Int) -> Float? {
    let cap = Float(min(max(limit, 0), 100)) / 100
    return current > cap ? cap : nil
  }
}
