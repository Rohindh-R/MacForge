import AppKit
import Foundation

/// Shared scheduling for the tweaks that act on apps left unused.
@MainActor
public class InactivityTweak {
  static let idleOption = "idle"

  let tracker = AppActivityTracker()
  private var timer: Timer?

  public required init() {}

  /// How long an app must be unused, in seconds.
  public var idleSeconds: TimeInterval {
    1800
  }

  /// What to do with an idle app. Subclasses override.
  public func handle(_ app: NSRunningApplication) {}

  public func startWatching() {
    guard timer == nil else {
      return
    }
    tracker.start()

    // Once a minute is fine: the thresholds are measured in tens of minutes, and a
    // tighter loop only raises the chance of acting on an app the user just left.
    let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.sweep() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
  }

  public func stopWatching() {
    timer?.invalidate()
    timer = nil
    tracker.stop()
  }

  func sweep(now: Date = Date()) {
    for app in tracker.staleApps(idleFor: idleSeconds, now: now) {
      handle(app)
    }
  }
}

/// `APP-02` — Hide apps that have not been used for a while.
///
/// Hiding is reversible and loses nothing, so this is the gentler of the pair.
@MainActor
public final class HideInactiveApps: InactivityTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "APP-02",
    title: "Hide inactive apps",
    blurb: "Hides apps you have not switched to for a while, without closing anything.",
    category: .apps,
    options: [
      FeatureOption(
        id: idleOption,
        title: "Hide after",
        kind: .duration(default: 1800, choices: [600, 1800, 3600, 7200])
      )
    ]
  )

  override public var idleSeconds: TimeInterval {
    TimeInterval(options.integer(Self.idleOption, default: 1800))
  }

  public func activate() throws {
    startWatching()
  }

  public func deactivate() {
    stopWatching()
  }

  override public func handle(_ app: NSRunningApplication) {
    guard !app.isHidden else {
      return
    }
    app.hide()
  }
}

/// `APP-01` — Quit apps that have not been used for a long time.
///
/// Quits are requested rather than forced, so an app with unsaved changes still
/// prompts instead of losing work. The shortest interval offered is deliberately long:
/// this closes things, and a hasty threshold turns a convenience into a hazard.
@MainActor
public final class QuitInactiveApps: InactivityTweak, Tweak {
  public static let metadata = FeatureMetadata(
    id: "APP-01",
    title: "Quit inactive apps",
    blurb: "Asks apps you have not used in a long time to quit. Unsaved work still prompts.",
    category: .apps,
    options: [
      FeatureOption(
        id: idleOption,
        title: "Quit after",
        kind: .duration(default: 7200, choices: [3600, 7200, 14400, 28800])
      )
    ]
  )

  override public var idleSeconds: TimeInterval {
    TimeInterval(options.integer(Self.idleOption, default: 7200))
  }

  public func activate() throws {
    startWatching()
  }

  public func deactivate() {
    stopWatching()
  }

  override public func handle(_ app: NSRunningApplication) {
    app.terminate()
  }
}
