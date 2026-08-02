import AppKit
import CoreGraphics
import Foundation

/// `UTIL-08` — Put the mouse pointer in the middle of the main display on wake.
///
/// After sleeping or locking, the pointer is wherever it was left, which on a
/// multi-display setup often means a screen you are not looking at.
@MainActor
public final class CenterPointerOnWake: Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-08",
    title: "Center the pointer on wake",
    blurb: "Moves the pointer to the middle of the main display after waking or unlocking.",
    category: .utilities
  )

  private var observers: [NSObjectProtocol] = []

  public init() {}

  public func activate() throws {
    guard observers.isEmpty else {
      return
    }

    // Waking and unlocking are separate events, and either can leave the pointer
    // stranded, so both are observed.
    observers.append(
      NSWorkspace.shared.notificationCenter.addObserver(
        forName: NSWorkspace.didWakeNotification,
        object: nil,
        queue: .main
      ) { _ in MainActor.assumeIsolated { Self.centerPointer() } }
    )

    observers.append(
      DistributedNotificationCenter.default().addObserver(
        forName: Notification.Name("com.apple.screenIsUnlocked"),
        object: nil,
        queue: .main
      ) { _ in MainActor.assumeIsolated { Self.centerPointer() } }
    )
  }

  public func deactivate() {
    for observer in observers {
      NSWorkspace.shared.notificationCenter.removeObserver(observer)
      DistributedNotificationCenter.default().removeObserver(observer)
    }
    observers.removeAll()
  }

  /// Moves the pointer to the centre of the main display.
  ///
  /// Exposed so the behaviour can be checked without waiting for a real wake.
  public static func centerPointer() {
    guard let screen = NSScreen.main else {
      return
    }

    let frame = screen.frame
    // CGWarpMouseCursorPosition uses top-left origin; NSScreen uses bottom-left.
    let global = NSScreen.screens.reduce(CGRect.null) { $0.union($1.frame) }
    let center = CGPoint(
      x: frame.midX,
      y: global.maxY - frame.midY
    )
    CGWarpMouseCursorPosition(center)
    // Without this the pointer jumps back to where the hardware thinks it is.
    CGAssociateMouseAndMouseCursorPosition(1)
  }
}
