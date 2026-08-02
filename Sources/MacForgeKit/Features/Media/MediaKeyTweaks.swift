import AppKit
import Foundation

/// The media keys macOS reports through system-defined events.
public enum MediaKey: Int32, CaseIterable, Sendable {
  case playPause = 16
  case next = 17
  case previous = 18
  case fastForward = 19
  case rewind = 20

  public var title: String {
    switch self {
    case .playPause: "Play / Pause"
    case .next: "Next"
    case .previous: "Previous"
    case .fastForward: "Fast Forward"
    case .rewind: "Rewind"
    }
  }

  /// The AppleScript command an app understands for this key.
  var scriptCommand: String {
    switch self {
    case .playPause: "playpause"
    case .next: "next track"
    case .previous: "previous track"
    case .fastForward: "next track"
    case .rewind: "previous track"
    }
  }
}

/// Which app media keys should reach.
public enum MediaTarget: Int, CaseIterable, Sendable {
  case music = 0
  case spotify = 1
  case podcasts = 2

  public var title: String {
    switch self {
    case .music: "Music"
    case .spotify: "Spotify"
    case .podcasts: "Podcasts"
    }
  }

  public var bundleID: String {
    switch self {
    case .music: "com.apple.Music"
    case .spotify: "com.spotify.client"
    case .podcasts: "com.apple.podcasts"
    }
  }
}

/// Decoding of the system-defined events that carry media keys.
public enum MediaKeyDecoder {
  /// Reads which media key an event carries, if any.
  ///
  /// The key and its pressed state are packed into one field, which is why this is
  /// worth isolating and testing rather than doing inline.
  public static func decode(data1: Int) -> (key: MediaKey, isDown: Bool)? {
    let keyCode = Int32((data1 & 0xFFFF_0000) >> 16)
    let keyFlags = data1 & 0x0000_FFFF
    let isDown = ((keyFlags & 0xFF00) >> 8) == 0x0A

    guard let key = MediaKey(rawValue: keyCode) else {
      return nil
    }
    return (key, isDown)
  }
}

/// `MEDIA-01` / `MEDIA-02` — Send media keys to a chosen app.
///
/// Without this, pressing Play with nothing running opens Music, which is rarely what
/// was wanted. The keys are swallowed and forwarded to the chosen app instead — and
/// only when it is already running, so Play never launches anything.
@MainActor
public final class RouteMediaKeys: Tweak {
  static let targetOption = "target"

  public static let metadata = FeatureMetadata(
    id: "MEDIA-02",
    title: "Send media keys to one app",
    blurb: "Routes Play and Next to your chosen player, and stops Play launching Music.",
    category: .media,
    tags: [.highlight],
    permissions: [.inputMonitoring, .automation],
    options: [
      FeatureOption(
        id: targetOption,
        title: "Send to",
        kind: .number(default: 0, range: 0 ... 2)
      )
    ]
  )

  /// System-defined events, which is how media keys arrive.
  private static let systemDefinedMask: CGEventMask = 1 << 14

  private var registered = false

  public init() {}

  var target: MediaTarget {
    MediaTarget(rawValue: options.integer(Self.targetOption, default: 0)) ?? .music
  }

  public func activate() throws {
    guard !registered else {
      return
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: Self.systemDefinedMask
    ) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    registered = false
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    guard let nsEvent = NSEvent(cgEvent: event.event), nsEvent.subtype.rawValue == 8 else {
      return .pass
    }
    guard let decoded = MediaKeyDecoder.decode(data1: nsEvent.data1) else {
      return .pass
    }
    // Act on the press, swallow the release, so one tap does not fire twice.
    guard decoded.isDown else {
      return .swallow
    }

    let chosen = target
    guard Self.isRunning(chosen) else {
      // Nothing to send to. Swallowing anyway is the point: it stops macOS opening
      // Music just because Play was pressed.
      return .swallow
    }

    let app = chosen == .spotify ? "Spotify" : (chosen == .music ? "Music" : "Podcasts")
    try? AppleScriptRunner.run("tell application \"\(app)\" to \(decoded.key.scriptCommand)")
    return .swallow
  }

  static func isRunning(_ target: MediaTarget) -> Bool {
    NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == target.bundleID }
  }
}

/// `KEY-10` — Make the brightness and volume keys move in smaller steps.
///
/// macOS already supports quarter steps with Shift-Option held; this makes that the
/// default so the modifier is not needed.
@MainActor
public final class PreciseMediaKeys: Tweak {
  public static let metadata = FeatureMetadata(
    id: "KEY-10",
    title: "Finer volume and brightness steps",
    blurb: "Makes the volume and brightness keys move a quarter step at a time.",
    category: .keyboard,
    permissions: [.inputMonitoring]
  )

  private static let systemDefinedMask: CGEventMask = 1 << 14
  private static let fineStepModifiers: CGEventFlags = [.maskShift, .maskAlternate]

  /// Keys macOS supports quarter-stepping for.
  static let fineSteppable: Set<Int32> = [
    0, // sound up
    1, // sound down
    2, // brightness up
    3 // brightness down
  ]

  private var registered = false

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: Self.systemDefinedMask
    ) { event in
      Self.handle(event)
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    registered = false
  }

  static func handle(_ event: TappedEvent) -> EventDisposition {
    guard let nsEvent = NSEvent(cgEvent: event.event), nsEvent.subtype.rawValue == 8 else {
      return .pass
    }
    let keyCode = Int32((nsEvent.data1 & 0xFFFF_0000) >> 16)
    guard fineSteppable.contains(keyCode) else {
      return .pass
    }

    // Holding the modifiers already gives quarter steps, so a user asking for the
    // coarse step by *not* holding them gets it by holding them — inverted, which is
    // the whole feature.
    guard !event.flags.contains(.maskShift) else {
      return .pass
    }
    event.event.flags = event.flags.union(fineStepModifiers)
    return .pass
  }
}
