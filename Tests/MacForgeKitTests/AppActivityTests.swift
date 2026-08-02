import Foundation
import Testing
@testable import MacForgeKit

/// Covers the idle rules without launching or quitting anything.
///
/// `APP-01` closes apps, so the selection rules carry real consequences and are tested
/// harder than most: a false positive here quits something the user was using.
@MainActor
struct AppActivityTests {
  private let now = Date(timeIntervalSince1970: 1_000_000)

  private func isStale(
    _ id: String = "com.example.app",
    lastActive: Date?,
    frontmost: String? = "com.example.other",
    own: String? = "com.rohindh.MacForge",
    idleFor: TimeInterval = 1800
  ) -> Bool {
    AppActivityTracker.isStale(
      AppActivityTracker.Candidate(
        bundleIdentifier: id,
        lastActive: lastActive,
        frontmost: frontmost,
        ownIdentifier: own
      ),
      idleFor: idleFor,
      now: now
    )
  }

  @Test func anAppIdleLongEnoughIsStale() {
    #expect(isStale(lastActive: now.addingTimeInterval(-3600)))
  }

  @Test func anAppIdleForExactlyTheThresholdIsStale() {
    #expect(isStale(lastActive: now.addingTimeInterval(-1800)))
  }

  @Test func anAppIdleForLessThanTheThresholdIsNot() {
    #expect(!isStale(lastActive: now.addingTimeInterval(-1799)))
  }

  @Test func theFrontmostAppIsNeverStale() {
    // Whatever the timestamps say, the app on screen is in use.
    #expect(!isStale(
      "com.example.app",
      lastActive: now.addingTimeInterval(-99999),
      frontmost: "com.example.app"
    ))
  }

  @Test func macForgeNeverActsOnItself() {
    // Quitting ourselves mid-sweep would leave the remaining apps unhandled.
    #expect(!isStale(
      "com.rohindh.MacForge",
      lastActive: now.addingTimeInterval(-99999),
      own: "com.rohindh.MacForge"
    ))
  }

  @Test func systemAppsAreExcluded() {
    for id in AppActivityTracker.alwaysExcluded {
      #expect(
        !isStale(id, lastActive: now.addingTimeInterval(-99999)),
        "\(id) should never be swept up"
      )
    }
  }

  @Test func anAppWithNoRecordedActivationIsNotStale() {
    // It started after tracking did. Treating "unknown" as "infinitely idle" would
    // quit an app the moment it launched.
    #expect(!isStale(lastActive: nil))
  }

  @Test func recordingAnActivationResetsIdleness() {
    let tracker = AppActivityTracker()
    tracker.record("com.example.app", at: now.addingTimeInterval(-3600))

    #expect(isStale(lastActive: now.addingTimeInterval(-3600), frontmost: nil, own: nil))

    tracker.record("com.example.app", at: now)

    #expect(!isStale(lastActive: now, frontmost: nil, own: nil))
  }

  @Test func quitThresholdsAreLongerThanHideThresholds() {
    // Hiding is reversible; quitting is not. A quit interval as short as a hide one
    // would make the destructive tweak the eager one.
    let hide = HideInactiveApps.metadata.options.first
    let quit = QuitInactiveApps.metadata.options.first

    guard case let .duration(hideDefault, hideChoices) = hide?.kind,
          case let .duration(quitDefault, quitChoices) = quit?.kind
    else {
      Issue.record("both tweaks should declare a duration option")
      return
    }

    #expect(quitDefault > hideDefault)
    #expect((quitChoices.min() ?? 0) > (hideChoices.min() ?? 0))
  }

  @Test func lifecycleIsIdempotent() {
    let tweak = HideInactiveApps()
    tweak.startWatching()
    tweak.startWatching()
    tweak.stopWatching()
    tweak.stopWatching()
  }
}
