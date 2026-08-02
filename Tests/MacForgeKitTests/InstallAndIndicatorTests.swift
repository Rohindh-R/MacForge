import Foundation
import Testing
@testable import MacForgeKit

@MainActor
struct InstallFromDMGTests {
  private func makeVolume(_ entries: [String]) throws -> URL {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("macforge-volume-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    for entry in entries {
      try FileManager.default.createDirectory(
        at: url.appendingPathComponent(entry),
        withIntermediateDirectories: true
      )
    }
    return url
  }

  @Test func findsASingleApp() throws {
    let volume = try makeVolume(["Thing.app", "Read Me.txt"])

    #expect(OfferToInstallFromDMG.installableApp(on: volume)?.lastPathComponent == "Thing.app")
  }

  @Test func offersNothingWhenThereIsNoApp() throws {
    let volume = try makeVolume(["Read Me.txt", "installer.pkg"])

    #expect(OfferToInstallFromDMG.installableApp(on: volume) == nil)
  }

  @Test func offersNothingWhenThereAreSeveralApps() throws {
    let volume = try makeVolume(["One.app", "Two.app"])

    // Guessing which of several the user meant would install the wrong thing.
    #expect(OfferToInstallFromDMG.installableApp(on: volume) == nil)
  }

  @Test func ignoresTheApplicationsSymlinkFolderName() throws {
    // Disk images usually ship an "Applications" alias next to the app; it is a
    // folder, not a .app, so it must not be mistaken for a second app.
    let volume = try makeVolume(["Thing.app", "Applications"])

    #expect(OfferToInstallFromDMG.installableApp(on: volume)?.lastPathComponent == "Thing.app")
  }

  @Test func installsIntoApplications() {
    let destination = OfferToInstallFromDMG.installDestination(
      for: URL(fileURLWithPath: "/Volumes/Thing 1.0/Thing.app")
    )

    #expect(destination.path == "/Applications/Thing.app")
  }
}

@MainActor
struct MicrophoneIndicatorTests {
  @Test func showsTheDefaultSymbolWhenNotWatching() {
    #expect(MicrophoneIndicator.symbolName(isWatching: false, isMuted: true)
      == "wrench.and.screwdriver")
  }

  @Test func showsTheDefaultSymbolWhenTheStateIsUnknown() {
    // A device with no mute control tells us nothing, so claiming "unmuted" would be
    // a false reassurance on a call.
    #expect(MicrophoneIndicator.symbolName(isWatching: true, isMuted: nil)
      == "wrench.and.screwdriver")
  }

  @Test func reflectsMuteState() {
    #expect(MicrophoneIndicator.symbolName(isWatching: true, isMuted: true) == "mic.slash.fill")
    #expect(MicrophoneIndicator.symbolName(isWatching: true, isMuted: false) == "mic.fill")
  }
}
