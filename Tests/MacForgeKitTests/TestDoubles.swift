import Foundation
@testable import MacForgeKit

@MainActor
final class StubTweak: Tweak {
  static let metadata = FeatureMetadata(
    id: "TEST-TWEAK",
    title: "Stub Tweak",
    blurb: "Does nothing at all.",
    category: .utilities
  )

  /// Set before ``activate()`` to make it fail.
  nonisolated(unsafe) static var activationError: FeatureError?

  /// Reset between tests, since the registry instantiates its own copies.
  nonisolated(unsafe) static var activateCount = 0
  nonisolated(unsafe) static var deactivateCount = 0

  static func reset() {
    activationError = nil
    activateCount = 0
    deactivateCount = 0
  }

  init() {}

  func activate() throws {
    if let error = Self.activationError {
      throw error
    }
    Self.activateCount += 1
  }

  func deactivate() {
    Self.deactivateCount += 1
  }
}

@MainActor
final class StubAction: FeatureAction {
  static let metadata = FeatureMetadata(
    id: "TEST-ACTION",
    title: "Stub Action",
    blurb: "Toggles something imaginary.",
    category: .systemToggles,
    tags: [.highlight]
  )

  nonisolated(unsafe) static var performCount = 0
  nonisolated(unsafe) static var performError: FeatureError?

  static func reset() {
    performCount = 0
    performError = nil
  }

  init() {}

  func perform() async throws {
    if let performError = Self.performError {
      throw performError
    }
    Self.performCount += 1
  }
}

@MainActor
final class AnotherStubAction: FeatureAction {
  static let metadata = FeatureMetadata(
    id: "TEST-ACTION-2",
    title: "Another Stub Action",
    blurb: "Also imaginary.",
    category: .systemToggles,
    tags: [.highlight]
  )

  init() {}

  func perform() async throws {}
}

/// A tweak that needs Accessibility, for exercising the permission gate.
@MainActor
final class PermissionedTweak: Tweak {
  static let metadata = FeatureMetadata(
    id: "TEST-PERMISSIONED",
    title: "Permissioned Tweak",
    blurb: "Needs Accessibility.",
    category: .windows,
    permissions: [.accessibility]
  )

  nonisolated(unsafe) static var activateCount = 0

  static func reset() {
    activateCount = 0
  }

  init() {}

  func activate() throws {
    Self.activateCount += 1
  }

  func deactivate() {}
}

/// An action that needs Automation, for exercising the permission gate.
@MainActor
final class PermissionedAction: FeatureAction {
  static let metadata = FeatureMetadata(
    id: "TEST-PERMISSIONED-ACTION",
    title: "Permissioned Action",
    blurb: "Needs Automation.",
    category: .systemToggles,
    permissions: [.automation]
  )

  nonisolated(unsafe) static var performCount = 0

  static func reset() {
    performCount = 0
  }

  init() {}

  func perform() async throws {
    Self.performCount += 1
  }
}

/// Permission checker with scriptable answers.
@MainActor
struct FakePermissionChecker: PermissionChecking {
  var granted: Set<Permission>

  init(granted: Set<Permission> = Set(Permission.allCases)) {
    self.granted = granted
  }

  func isGranted(_ permission: Permission) -> Bool {
    granted.contains(permission)
  }
}

/// An isolated `UserDefaults` suite so tests never touch the real domain.
enum TestDefaults {
  static func make(_ name: String = UUID().uuidString) -> UserDefaults {
    guard let defaults = UserDefaults(suiteName: name) else {
      fatalError("Could not create UserDefaults suite \(name)")
    }
    defaults.removePersistentDomain(forName: name)
    return defaults
  }
}
