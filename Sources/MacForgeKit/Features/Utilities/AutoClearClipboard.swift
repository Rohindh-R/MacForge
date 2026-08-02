import AppKit
import Foundation

/// `UTIL-06` — Clear the clipboard after it has sat untouched for a while.
///
/// Any running app can read the clipboard silently, so a password or token copied and
/// forgotten stays exposed for as long as it is there. The timer restarts whenever the
/// clipboard changes, so something just copied is never taken away mid-use.
@MainActor
public final class AutoClearClipboard: Tweak {
  static let intervalOption = "interval"

  public static let metadata = FeatureMetadata(
    id: "UTIL-06",
    title: "Clear the clipboard automatically",
    blurb: "Empties the clipboard once it has been untouched for a while.",
    category: .utilities,
    options: [
      FeatureOption(
        id: intervalOption,
        title: "Clear after",
        kind: .duration(default: 300, choices: [60, 300, 600, 1800, 3600])
      )
    ]
  )

  /// How often the clipboard is polled. `NSPasteboard` has no change notification, so
  /// the change count has to be sampled.
  private static let pollInterval: TimeInterval = 2

  private var timer: Timer?
  private var lastChangeCount = 0
  private var unchangedFor: TimeInterval = 0

  public init() {}

  private var interval: TimeInterval {
    TimeInterval(options.integer(Self.intervalOption, default: 300))
  }

  public func activate() throws {
    guard timer == nil else {
      return
    }

    lastChangeCount = NSPasteboard.general.changeCount
    unchangedFor = 0

    let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.tick() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  public func deactivate() {
    timer?.invalidate()
    timer = nil
  }

  /// Advances the idle timer, clearing the clipboard once it has been idle long enough.
  ///
  /// Exposed so the logic can be driven without waiting in real time.
  func tick(now: TimeInterval = 0) {
    let changeCount = NSPasteboard.general.changeCount

    guard changeCount == lastChangeCount else {
      // Something new was copied; start counting again.
      lastChangeCount = changeCount
      unchangedFor = 0
      return
    }

    unchangedFor += now > 0 ? now : Self.pollInterval

    guard unchangedFor >= interval else {
      return
    }

    // An already-empty clipboard needs no clearing, and clearing it would bump the
    // change count and restart the cycle forever.
    let isEmpty = NSPasteboard.general.types?.isEmpty ?? true
    if !isEmpty {
      NSPasteboard.general.clearContents()
    }
    lastChangeCount = NSPasteboard.general.changeCount
    unchangedFor = 0
  }
}
