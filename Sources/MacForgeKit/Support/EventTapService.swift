import AppKit
@preconcurrency import CoreGraphics
import Foundation
import OSLog

/// What a handler wants done with an event.
public enum EventDisposition {
  /// Let it through unchanged.
  case pass

  /// Stop it reaching the app it was headed for.
  case swallow
}

/// A keyboard or mouse event, with the context handlers need to decide about it.
public struct TappedEvent {
  public let event: CGEvent
  public let type: CGEventType

  /// Bundle identifier of the app the event is headed for.
  public let frontmostBundleID: String?

  public var keyCode: Int64 {
    event.getIntegerValueField(.keyboardEventKeycode)
  }

  public var flags: CGEventFlags {
    event.flags
  }

  /// Whether exactly the given modifiers are held, ignoring caps lock and numeric pad.
  ///
  /// Exact matching matters: a handler for Command-X must not fire on Shift-Command-X,
  /// which usually means something else entirely.
  public func hasExactly(_ modifiers: CGEventFlags) -> Bool {
    let interesting: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
    return flags.intersection(interesting) == modifiers
  }
}

/// The single system-wide event tap.
///
/// One tap serves every feature that needs to see input. A tap per feature would put
/// dozens of hops in the keyboard path, and one misbehaving tap can get the whole
/// process disabled by the system.
///
/// The tap is installed only while at least one handler is registered, which is what
/// makes "off" genuinely cost nothing.
@MainActor
public final class EventTapService {
  public static let shared = EventTapService()

  /// Decides what happens to one event.
  public typealias Handler = (TappedEvent) -> EventDisposition

  private struct Registration {
    let id: String
    let mask: CGEventMask
    let handler: Handler
  }

  private var registrations: [Registration] = []
  private var tap: CFMachPort?
  private var runLoopSource: CFRunLoopSource?
  private let log = Logger(subsystem: "com.rohindh.MacForge", category: "EventTap")

  private init() {}

  /// Whether the tap is currently installed.
  public var isRunning: Bool {
    tap != nil
  }

  /// Number of registered handlers, for diagnostics.
  public var handlerCount: Int {
    registrations.count
  }

  /// Adds a handler and installs the tap if this is the first one.
  ///
  /// - Throws: ``FeatureError/missingPermission(_:)`` if Input Monitoring has not been
  ///   granted, since the tap cannot be created without it.
  public func register(id: String, mask: CGEventMask, handler: @escaping Handler) throws {
    registrations.removeAll { $0.id == id }
    registrations.append(Registration(id: id, mask: mask, handler: handler))

    // The tap's mask is fixed at creation, so adding a handler that wants new event
    // types means rebuilding it.
    reinstall()

    guard tap != nil else {
      registrations.removeAll { $0.id == id }
      throw FeatureError.missingPermission(.inputMonitoring)
    }
  }

  /// Removes a handler and uninstalls the tap once the last one is gone.
  public func unregister(id: String) {
    registrations.removeAll { $0.id == id }
    reinstall()
  }

  /// Routes one event through the registered handlers.
  ///
  /// Exposed so the dispatch order can be tested without a real tap.
  ///
  /// - Returns: `.swallow` if any handler wants the event stopped. The first swallow
  ///   wins and the remaining handlers are skipped, because a swallowed event is not
  ///   going to reach anything and running more handlers would let two features both
  ///   act on one keystroke.
  func dispatch(_ tapped: TappedEvent) -> EventDisposition {
    for registration in registrations {
      guard registration.mask & (1 << UInt64(tapped.type.rawValue)) != 0 else {
        continue
      }
      if registration.handler(tapped) == .swallow {
        return .swallow
      }
    }
    return .pass
  }

  // MARK: - Tap lifecycle

  private func reinstall() {
    uninstall()
    guard !registrations.isEmpty else {
      return
    }

    let mask = registrations.reduce(CGEventMask(0)) { $0 | $1.mask }
    let context = Unmanaged.passUnretained(self).toOpaque()

    guard let port = CGEvent.tapCreate(
      tap: .cgSessionEventTap,
      place: .headInsertEventTap,
      options: .defaultTap,
      eventsOfInterest: mask,
      callback: { _, type, event, refcon in
        guard let refcon else {
          return Unmanaged.passUnretained(event)
        }
        let service = Unmanaged<EventTapService>.fromOpaque(refcon).takeUnretainedValue()
        // The tap is added to the main run loop, so this callback is already on the
        // main thread; the result is written to a local because CGEvent is not
        // Sendable and cannot be returned out of the isolated closure.
        nonisolated(unsafe) var result: Unmanaged<CGEvent>?
        MainActor.assumeIsolated { result = service.handle(type: type, event: event) }
        return result
      },
      userInfo: context
    ) else {
      log.error("Could not create the event tap; Input Monitoring is probably not granted")
      return
    }

    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)

    tap = port
    runLoopSource = source
  }

  private func uninstall() {
    if let tap {
      CGEvent.tapEnable(tap: tap, enable: false)
      CFMachPortInvalidate(tap)
    }
    if let runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
    }
    tap = nil
    runLoopSource = nil
  }

  private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
    // macOS disables a tap that takes too long, and does not re-enable it. Without
    // this the app would silently stop responding to every remapped key.
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap {
        log.warning("Event tap was disabled by the system; re-enabling")
        CGEvent.tapEnable(tap: tap, enable: true)
      }
      return Unmanaged.passUnretained(event)
    }

    let tapped = TappedEvent(
      event: event,
      type: type,
      frontmostBundleID: NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    )

    return dispatch(tapped) == .swallow ? nil : Unmanaged.passUnretained(event)
  }
}

public extension CGEventMask {
  /// Key presses and releases.
  static var keyboard: CGEventMask {
    (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
  }

  /// Key presses only.
  static var keyDown: CGEventMask {
    1 << CGEventType.keyDown.rawValue
  }

  /// Modifier changes, for the hyper key.
  static var flagsChanged: CGEventMask {
    1 << CGEventType.flagsChanged.rawValue
  }

  /// Other mouse buttons, for middle-click handling.
  static var otherMouse: CGEventMask {
    (1 << CGEventType.otherMouseDown.rawValue) | (1 << CGEventType.otherMouseUp.rawValue)
  }
}

/// Virtual key codes used by the remapping features.
public enum KeyCode {
  public static let delete: Int64 = 51
  public static let forwardDelete: Int64 = 117
  public static let returnKey: Int64 = 36
  public static let keypadEnter: Int64 = 76
  public static let escape: Int64 = 53
  public static let tab: Int64 = 48
  public static let space: Int64 = 49
  public static let letterC: Int64 = 8
  public static let letterN: Int64 = 45
  public static let letterQ: Int64 = 12
  public static let letterT: Int64 = 17
  public static let letterV: Int64 = 9
  public static let letterW: Int64 = 13
  public static let letterX: Int64 = 7
  public static let leftBracket: Int64 = 33
  public static let rightBracket: Int64 = 30
  public static let downArrow: Int64 = 125
  public static let upArrow: Int64 = 126
  public static let leftArrow: Int64 = 123
  public static let rightArrow: Int64 = 124
  public static let letterH: Int64 = 4
  public static let letterM: Int64 = 46
}
