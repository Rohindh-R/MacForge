import AppKit
import Foundation

/// The keyboard backlight, through the private CoreBrightness client.
@MainActor
public enum KeyboardBacklight {
  /// The built-in keyboard's identifier in CoreBrightness terms.
  ///
  /// Zero addresses the built-in keyboard; external keyboards have their own numbers,
  /// which are not enumerable through any interface found in the spike.
  static let builtIn: UInt64 = 1

  private static func client() -> NSObject? {
    _ = dlopen(
      "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",
      RTLD_LAZY
    )
    guard let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
      return nil
    }
    return type.init()
  }

  /// Whether the backlight can be driven on this Mac.
  public static var isSupported: Bool {
    guard let client = client() else {
      return false
    }
    return client.responds(to: NSSelectorFromString("setBrightness:forKeyboard:"))
  }

  /// Current brightness, from 0 to 1.
  public static func brightness() -> Float? {
    guard let client = client() else {
      return nil
    }
    let selector = NSSelectorFromString("brightnessForKeyboard:")
    guard client.responds(to: selector), let implementation = client.method(for: selector) else {
      return nil
    }
    typealias Getter = @convention(c) (NSObject, Selector, UInt64) -> Float
    return unsafeBitCast(implementation, to: Getter.self)(client, selector, builtIn)
  }

  public static func setBrightness(_ value: Float) throws {
    guard let client = client() else {
      throw FeatureError.unsupported(reason: "this Mac has no controllable keyboard backlight")
    }
    let selector = NSSelectorFromString("setBrightness:forKeyboard:")
    guard client.responds(to: selector), let implementation = client.method(for: selector) else {
      throw FeatureError.unsupported(reason: "this macOS version does not expose the backlight")
    }
    typealias Setter = @convention(c) (NSObject, Selector, Float, UInt64) -> Bool
    _ = unsafeBitCast(implementation, to: Setter.self)(
      client, selector, min(max(value, 0), 1), builtIn
    )
  }

  /// The brightness one step up or down from a starting point.
  ///
  /// Steps are a sixteenth, matching what the hardware keys do, so mixing the two does
  /// not produce jumps of different sizes.
  public static func stepped(from current: Float, by steps: Int) -> Float {
    min(max(current + Float(steps) * 0.0625, 0), 1)
  }
}

/// `KEY-09` — Raise the keyboard backlight.
@MainActor
public final class KeyboardBrightnessUp: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "KEY-09",
    title: "Keyboard backlight up",
    blurb: "Raises the keyboard backlight, for Macs whose keyboard has no such key.",
    category: .keyboard,
    tags: [.fragile]
  )

  public init() {}

  public func perform() async throws {
    guard let current = KeyboardBacklight.brightness() else {
      throw FeatureError.unsupported(reason: "this Mac has no controllable keyboard backlight")
    }
    try KeyboardBacklight.setBrightness(KeyboardBacklight.stepped(from: current, by: 1))
  }
}

/// `KEY-09` — Lower the keyboard backlight.
@MainActor
public final class KeyboardBrightnessDown: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "KEY-09-down",
    title: "Keyboard backlight down",
    blurb: "Lowers the keyboard backlight.",
    category: .keyboard,
    tags: [.fragile]
  )

  public init() {}

  public func perform() async throws {
    guard let current = KeyboardBacklight.brightness() else {
      throw FeatureError.unsupported(reason: "this Mac has no controllable keyboard backlight")
    }
    try KeyboardBacklight.setBrightness(KeyboardBacklight.stepped(from: current, by: -1))
  }
}

/// `MEDIA-10` — Show the Sound menu bar icon only when the state is worth seeing.
///
/// Control Centre can pin the Sound item permanently or hide it, but not show it
/// conditionally. This drives that setting from the actual mute state.
@MainActor
public final class ConditionalSoundIcon: Tweak {
  static let modeOption = "mode"

  public static let metadata = FeatureMetadata(
    id: "MEDIA-10",
    title: "Show the sound icon only when muted",
    blurb: "Hides the Sound menu bar item unless it is telling you something.",
    category: .media,
    tags: [.fragile],
    options: [
      FeatureOption(
        id: modeOption,
        title: "Show when",
        kind: .number(default: 0, range: 0 ... 1)
      )
    ]
  )

  static let domain = SystemDefaults.Domain("com.apple.controlcenter")
  static let key = "NSStatusItem Visible Sound"

  private var timer: Timer?
  private var recorder: TweakStateRecorder {
    TweakStateRecorder(featureID: Self.metadata.id)
  }

  public init() {}

  /// Whether to show the icon when muted (0) or when unmuted (1).
  var showsWhenMuted: Bool {
    options.integer(Self.modeOption, default: 0) == 0
  }

  public func activate() throws {
    guard timer == nil else {
      return
    }
    recorder.captureIfNeeded(SystemDefaults.rawValue(Self.key, in: Self.domain))

    let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.sync() }
    }
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    sync()
  }

  public func deactivate() {
    timer?.invalidate()
    timer = nil

    let state = recorder
    defer { state.clear() }
    guard let prior = state.recorded() else {
      return
    }
    try? SystemDefaults.restore(prior, key: Self.key, in: Self.domain)
  }

  func sync() {
    guard let device = try? AudioSystem.defaultDevice(.output),
          let muted = AudioSystem.isMuted(device, .output)
    else {
      return
    }
    let shouldShow = showsWhenMuted ? muted : !muted
    let currently = SystemDefaults.bool(Self.key, in: Self.domain, default: true)

    // Writing on every tick would restart Control Centre twice a second.
    guard shouldShow != currently else {
      return
    }
    try? SystemDefaults.setBool(shouldShow, key: Self.key, in: Self.domain)
  }
}

/// `DOCK-12` — Stop the Dock appearing when the pointer reaches the screen edge.
///
/// Sets the show delay so high that the Dock never appears on hover, while leaving the
/// keyboard shortcut working. Mutually exclusive with `DOCK-13`, which sets the same
/// delay to zero — enabling both means the last one wins, which is inherent to them
/// being opposites rather than a bug.
@MainActor
public final class PreventDockOnHover: Tweak {
  public static let metadata = FeatureMetadata(
    id: "DOCK-12",
    title: "Stop the Dock appearing on hover",
    blurb: "Keeps an auto-hidden Dock hidden until you ask for it with the shortcut.",
    category: .dock,
    tags: [.fragile]
  )

  static let domain = SystemDefaults.Domain.dock
  static let key = "autohide-delay"

  /// Long enough that no realistic hover reaches it.
  static let blockingDelay: Double = 1000

  private var recorder: TweakStateRecorder {
    TweakStateRecorder(featureID: Self.metadata.id)
  }

  public init() {}

  public func activate() throws {
    let prior = SystemDefaults.rawValue(Self.key, in: Self.domain)
    guard prior != .unsupported else {
      throw FeatureError.failed(reason: "The Dock delay holds a value MacForge cannot restore.")
    }
    recorder.captureIfNeeded(prior)
    try SystemDefaults.setDouble(Self.blockingDelay, key: Self.key, in: Self.domain)
  }

  public func deactivate() {
    let state = recorder
    defer { state.clear() }
    guard let prior = state.recorded() else {
      return
    }
    try? SystemDefaults.restore(prior, key: Self.key, in: Self.domain)
  }
}
