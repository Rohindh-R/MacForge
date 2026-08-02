import Foundation
import Testing
@testable import MacForgeKit

/// Telling a domain's own settings apart from the ones it inherits.
///
/// `CFPreferencesCopyAppValue` walks the search chain, so an app that has never had a
/// setting still answers with the system's. Everything MacForge restores depends on
/// getting this distinction right: recording an inherited value and writing it back
/// plants a setting where there was none, which is a change rather than an undo.
@MainActor
struct InheritedPreferenceTests {
  /// A scratch domain, so nothing here depends on or disturbs real settings.
  private var domain: SystemDefaults.Domain {
    SystemDefaults.Domain("com.rohindh.MacForge.tests.inherited")
  }

  private func clean(_ key: String) {
    try? SystemDefaults.remove(key: key, in: domain)
    try? SystemDefaults.remove(key: key, in: .global)
    removeScratchDomain()
  }

  /// Removes the scratch domain's file as well as its keys.
  ///
  /// Clearing a key leaves the domain behind as an empty plist, so a test suite that
  /// only cleared keys would deposit a file in `~/Library/Preferences` on every machine
  /// it ever ran on. Only ever this suite's own domain, which nothing else writes to.
  private func removeScratchDomain() {
    let plist = FileManager.default.homeDirectoryForCurrentUser
      .appending(path: "Library/Preferences/\(domain.identifier).plist")
    try? FileManager.default.removeItem(at: plist)
  }

  @Test func aValueInheritedFromTheGlobalDomainIsNotTheDomainsOwn() throws {
    let key = "MacForgeInheritedProbe"
    clean(key)
    defer { clean(key) }

    try SystemDefaults.setBool(true, key: key, in: .global)

    // The domain itself holds nothing, so there is nothing for a restore to put back.
    // Whether the resolving read sees the global value is CoreFoundation's business
    // and is cached per domain within a process, so it is not asserted here.
    #expect(SystemDefaults.ownValue(key, in: domain) == nil)
    #expect(SystemDefaults.rawValue(key, in: domain) == .unset)
  }

  /// The whole point: turning a tweak on and back off must leave an inherited setting
  /// exactly as inherited, not copy it down into the app's own domain.
  @Test func restoringAnInheritedValueLeavesTheDomainWithoutOneOfItsOwn() throws {
    let key = "MacForgeInheritedRestoreProbe"
    clean(key)
    defer { clean(key) }

    try SystemDefaults.setBool(true, key: key, in: .global)

    let prior = SystemDefaults.rawValue(key, in: domain)
    try SystemDefaults.setBool(false, key: key, in: domain)
    try SystemDefaults.restore(prior, key: key, in: domain)

    #expect(SystemDefaults.ownValue(key, in: domain) == nil)
    // And the setting it was inheriting from is untouched, which is the thing a copied
    // -down restore would have quietly diverged from.
    #expect(SystemDefaults.rawValue(key, in: .global) == .bool(true))
  }

  @Test func aDomainsOwnValueIsStillReadBack() throws {
    let key = "MacForgeOwnProbe"
    clean(key)
    defer { clean(key) }

    try SystemDefaults.setInt(42, key: key, in: domain)

    #expect(SystemDefaults.rawValue(key, in: domain) == .integer(42))
  }

  /// An own value must win over an inherited one, or a restore would wipe it.
  @Test func anOwnValueShadowsAnInheritedOne() throws {
    let key = "MacForgeShadowProbe"
    clean(key)
    defer { clean(key) }

    try SystemDefaults.setBool(true, key: key, in: .global)
    try SystemDefaults.setBool(false, key: key, in: domain)

    #expect(SystemDefaults.rawValue(key, in: domain) == .bool(false))
  }

  @Test func ownArraySeesOnlyTheDomainsOwnArray() throws {
    let key = "MacForgeArrayProbe"
    clean(key)
    defer { clean(key) }

    try SystemDefaults.setArray(["inherited"], key: key, in: .global)

    #expect(SystemDefaults.ownArray(key, in: domain) == nil)

    try SystemDefaults.setArray(["mine"], key: key, in: domain)

    #expect(SystemDefaults.ownArray(key, in: domain)?.count == 1)
  }
}
