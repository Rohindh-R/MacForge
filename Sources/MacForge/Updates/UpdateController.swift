import Sparkle
import SwiftUI

/// Checking for new versions of MacForge.
///
/// Sparkle wants a long-lived controller and offers its own `canCheckForUpdates` flag,
/// which is what keeps the menu item from being clickable while a check is already
/// running. That flag is only observable through KVO, so it is mirrored here into
/// something SwiftUI can watch.
@MainActor
@Observable
final class UpdateController {
  /// Whether the menu item should be clickable.
  private(set) var canCheck = false

  /// Whether this build can accept updates at all.
  ///
  /// A build with no public key cannot verify anything, so there is no such thing as
  /// an update it would install.
  let isConfigured: Bool

  @ObservationIgnored
  private let updater: SPUStandardUpdaterController?

  @ObservationIgnored
  private var observation: NSKeyValueObservation?

  init() {
    // Sparkle refuses to start without a public key and says so in a modal alert. On a
    // build that was never given one — every local build, and every release until the
    // key pair exists — that alert would greet the user at each launch, complaining
    // about something they did not do and cannot fix. So the updater is simply not
    // started, and the menu item stays disabled.
    let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
    isConfigured = !(key ?? "").trimmingCharacters(in: .whitespaces).isEmpty

    guard isConfigured else {
      updater = nil
      return
    }

    // Started immediately: the point of automatic checks is that they happen without
    // anyone opening a menu.
    let controller = SPUStandardUpdaterController(
      startingUpdater: true,
      updaterDelegate: nil,
      userDriverDelegate: nil
    )
    updater = controller
    observation = controller.updater.observe(
      \.canCheckForUpdates,
      options: [.initial, .new]
    ) { [weak self] updater, _ in
      MainActor.assumeIsolated { self?.canCheck = updater.canCheckForUpdates }
    }
  }

  /// Checks now, showing Sparkle's own window whatever the outcome.
  ///
  /// Distinct from the automatic check, which stays silent unless there is something
  /// to report: someone who picked the menu item wants an answer either way.
  func checkForUpdates() {
    updater?.checkForUpdates(nil)
  }
}
