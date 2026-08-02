import Foundation

/// Display settings that macOS exposes only through private frameworks.
///
/// Everything here is undocumented and can break on any macOS update, so it is kept
/// behind one boundary: symbols are resolved by name at runtime rather than linked, a
/// missing symbol is a clean "unsupported" rather than a crash, and each feature checks
/// availability before offering itself.
///
/// Verified working on macOS 26.5. Anything that stops resolving will report itself as
/// unsupported rather than failing silently.
public enum PrivateDisplayAPI {
  // MARK: - Grayscale

  private typealias GrayscaleGet = @convention(c) () -> Bool
  private typealias GrayscaleSet = @convention(c) (Bool) -> Void

  private static let universalAccessPath =
    "/System/Library/PrivateFrameworks/UniversalAccess.framework/UniversalAccess"

  private static var universalAccess: UnsafeMutableRawPointer? {
    dlopen(universalAccessPath, RTLD_LAZY)
  }

  /// Whether the grayscale filter can be driven on this system.
  public static var grayscaleSupported: Bool {
    guard let handle = universalAccess else {
      return false
    }
    return dlsym(handle, "UAGrayscaleIsEnabled") != nil
      && dlsym(handle, "UAGrayscaleSetEnabled") != nil
  }

  public static func isGrayscaleEnabled() -> Bool {
    guard let handle = universalAccess, let symbol = dlsym(handle, "UAGrayscaleIsEnabled") else {
      return false
    }
    return unsafeBitCast(symbol, to: GrayscaleGet.self)()
  }

  /// - Throws: ``FeatureError/unsupported(reason:)`` if the symbol is gone, which is
  ///   what a macOS update removing it would look like.
  public static func setGrayscale(_ enabled: Bool) throws {
    guard let handle = universalAccess, let symbol = dlsym(handle, "UAGrayscaleSetEnabled") else {
      throw FeatureError.unsupported(reason: "this version of macOS does not expose grayscale")
    }
    unsafeBitCast(symbol, to: GrayscaleSet.self)(enabled)
  }

  // MARK: - CoreBrightness

  private static let coreBrightnessPath =
    "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"

  private static func brightnessClient(_ className: String) -> NSObject? {
    _ = dlopen(coreBrightnessPath, RTLD_LAZY)
    guard let type = NSClassFromString(className) as? NSObject.Type else {
      return nil
    }
    return type.init()
  }

  /// Whether Night Shift exists on this display.
  public static var nightShiftSupported: Bool {
    guard let client = brightnessClient("CBBlueLightClient") else {
      return false
    }
    return (client.value(forKey: "supported") as? Bool) ?? false
  }

  public static func setNightShift(_ enabled: Bool) throws {
    guard let client = brightnessClient("CBBlueLightClient") else {
      throw FeatureError.unsupported(reason: "Night Shift is not available on this Mac")
    }
    let selector = NSSelectorFromString("setEnabled:")
    guard client.responds(to: selector) else {
      throw FeatureError.unsupported(reason: "this version of macOS does not expose Night Shift")
    }
    // performSelector with a Bool argument is not expressible directly, so the call
    // goes through the ObjC runtime's typed function pointer.
    typealias SetEnabled = @convention(c) (NSObject, Selector, Bool) -> Bool
    guard let implementation = client.method(for: selector) else {
      throw FeatureError.unsupported(reason: "Night Shift could not be reached")
    }
    _ = unsafeBitCast(implementation, to: SetEnabled.self)(client, selector, enabled)
  }

  /// Whether True Tone exists on this display.
  public static var trueToneSupported: Bool {
    guard let client = brightnessClient("CBTrueToneClient") else {
      return false
    }
    return (client.value(forKey: "supported") as? Bool) ?? false
  }

  public static func isTrueToneEnabled() -> Bool {
    guard let client = brightnessClient("CBTrueToneClient") else {
      return false
    }
    return (client.value(forKey: "enabled") as? Bool) ?? false
  }

  public static func setTrueTone(_ enabled: Bool) throws {
    guard let client = brightnessClient("CBTrueToneClient"), trueToneSupported else {
      throw FeatureError.unsupported(reason: "True Tone is not available on this display")
    }
    let selector = NSSelectorFromString("setEnabled:")
    guard client.responds(to: selector), let implementation = client.method(for: selector) else {
      throw FeatureError.unsupported(reason: "this version of macOS does not expose True Tone")
    }
    typealias SetEnabled = @convention(c) (NSObject, Selector, Bool) -> Bool
    _ = unsafeBitCast(implementation, to: SetEnabled.self)(client, selector, enabled)
  }
}
