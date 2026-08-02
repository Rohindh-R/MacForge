import AppKit
import Foundation

/// Tracks when each running app was last in front.
///
/// macOS reports which app is frontmost but keeps no history, so idleness has to be
/// accumulated by watching activation events from the moment tracking starts.
@MainActor
public final class AppActivityTracker {
  /// Bundle identifiers that must never be acted on.
  ///
  /// Finder ignores a quit request anyway, and acting on ourselves mid-sweep would
  /// stop the remaining apps being handled.
  public static let alwaysExcluded: Set<String> = [
    "com.apple.finder",
    "com.apple.dock",
    "com.apple.systemuiserver"
  ]

  private var lastActive: [String: Date] = [:]
  private var observer: NSObjectProtocol?

  public init() {}

  public func start(now: Date = Date()) {
    guard observer == nil else {
      return
    }

    // Apps already running when tracking starts have no recorded activation, so they
    // are treated as active now. Otherwise every one of them would look infinitely
    // idle and be swept up on the first pass.
    for app in NSWorkspace.shared.runningApplications {
      guard app.activationPolicy == .regular, let id = app.bundleIdentifier else {
        continue
      }
      lastActive[id] = now
    }

    observer = NSWorkspace.shared.notificationCenter.addObserver(
      forName: NSWorkspace.didActivateApplicationNotification,
      object: nil,
      queue: .main
    ) { [weak self] notification in
      let key = NSWorkspace.applicationUserInfoKey
      guard let app = notification.userInfo?[key] as? NSRunningApplication,
            let id = app.bundleIdentifier
      else {
        return
      }
      MainActor.assumeIsolated { self?.record(id, at: Date()) }
    }
  }

  public func stop() {
    if let observer {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
    }
    observer = nil
    lastActive.removeAll()
  }

  func record(_ bundleIdentifier: String, at date: Date) {
    lastActive[bundleIdentifier] = date
  }

  /// Apps that have been out of use for at least `idleFor` seconds.
  public func staleApps(idleFor: TimeInterval, now: Date = Date()) -> [NSRunningApplication] {
    let frontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    let ownIdentifier = Bundle.main.bundleIdentifier

    return NSWorkspace.shared.runningApplications.filter { app in
      // Agents and daemons have no window to hide and are not what the user means.
      guard app.activationPolicy == .regular, let id = app.bundleIdentifier else {
        return false
      }
      let candidate = Candidate(
        bundleIdentifier: id,
        lastActive: lastActive[id],
        frontmost: frontmost,
        ownIdentifier: ownIdentifier
      )
      return Self.isStale(candidate, idleFor: idleFor, now: now)
    }
  }

  /// One app, and the context needed to judge whether it is idle.
  struct Candidate {
    let bundleIdentifier: String
    let lastActive: Date?
    let frontmost: String?
    let ownIdentifier: String?
  }

  /// Whether one app qualifies as idle.
  ///
  /// Separated from `NSWorkspace` so the rules can be tested without launching apps.
  ///
  /// - Returns: `false` for the frontmost app, for MacForge itself, for the always
  ///   excluded system apps, and for anything with no recorded activation.
  static func isStale(_ candidate: Candidate, idleFor: TimeInterval, now: Date) -> Bool {
    guard !alwaysExcluded.contains(candidate.bundleIdentifier.lowercased()) else {
      return false
    }
    guard candidate.bundleIdentifier != candidate.ownIdentifier else {
      return false
    }
    // The app being used right now is never idle, whatever the timestamps say.
    guard candidate.bundleIdentifier != candidate.frontmost else {
      return false
    }
    // No recorded activation means the app started after tracking did and has not
    // been used since; treating that as infinitely idle would sweep it up unfairly.
    guard let lastActive = candidate.lastActive else {
      return false
    }

    return now.timeIntervalSince(lastActive) >= idleFor
  }
}
