import MacForgeKit
import SwiftUI

/// MacForge's own settings, as distinct from the features it manages.
///
/// The main window is a catalogue of things to switch on. Anything about MacForge
/// itself — permissions, launching, updates — belongs here, where macOS users already
/// expect to find it under ⌘, rather than mixed into the list of features.
struct SettingsWindow: View {
  let macForge: MacForge
  let updates: UpdateController
  let prompter: PermissionPrompter

  var body: some View {
    TabView {
      GeneralSettings(macForge: macForge, updates: updates)
        .tabItem { Label("General", systemImage: "gearshape") }

      PermissionsView(macForge: macForge, prompter: prompter)
        .tabItem { Label("Permissions", systemImage: "lock.shield") }

      AboutSettings()
        .tabItem { Label("About", systemImage: "info.circle") }
    }
    .frame(width: 560, height: 460)
  }
}

/// Launching, updating, and starting over.
struct GeneralSettings: View {
  let macForge: MacForge
  let updates: UpdateController

  @State private var launchesAtLogin = LoginItem.isEnabled
  @State private var loginError: String?
  @State private var isConfirmingReset = false

  var body: some View {
    Form {
      Section {
        Toggle("Launch MacForge at login", isOn: Binding(
          get: { launchesAtLogin },
          set: { setLaunchAtLogin($0) }
        ))
        if LoginItem.needsApproval {
          Text("Waiting for approval in System Settings ▸ General ▸ Login Items.")
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        if let loginError {
          Text(loginError)
            .font(.callout)
            .foregroundStyle(.orange)
        }
      } header: {
        Text("Startup")
      } footer: {
        Text("Most features only apply while MacForge is running.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }

      if updates.isConfigured {
        Section("Updates") {
          Button("Check for Updates…") { updates.checkForUpdates() }
            .disabled(!updates.canCheck)
        }
      }

      Section {
        Button("Reset All Changes…", role: .destructive) { isConfirmingReset = true }
      } header: {
        Text("Starting over")
      } footer: {
        Text("Turns off every feature and puts back every setting MacForge changed. "
          + "Files that were moved or renamed stay where they are.")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    }
    .formStyle(.grouped)
    .confirmationDialog(
      "Turn off every feature?",
      isPresented: $isConfirmingReset,
      titleVisibility: .visible
    ) {
      Button("Reset Everything", role: .destructive) { macForge.features.resetAll() }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Every setting MacForge changed goes back to what it was. This cannot undo "
        + "files that were moved or renamed.")
    }
  }

  /// Writes the login item, then reads back what macOS actually did.
  ///
  /// The switch follows the system rather than the click: registering can end up
  /// awaiting approval, and a switch that showed "on" in that state would be lying.
  private func setLaunchAtLogin(_ enabled: Bool) {
    do {
      try LoginItem.setEnabled(enabled)
      loginError = nil
    } catch {
      loginError = error.localizedDescription
    }
    launchesAtLogin = LoginItem.isEnabled
  }
}

/// What this is and which version of it.
struct AboutSettings: View {
  private var version: String {
    let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
      as? String ?? "—"
    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
    return "\(short) (\(build))"
  }

  var body: some View {
    VStack(spacing: 14) {
      Spacer()
      if let icon = NSApp.applicationIconImage {
        Image(nsImage: icon)
          .resizable()
          .frame(width: 96, height: 96)
      }
      VStack(spacing: 4) {
        Text("MacForge")
          .font(.title2.weight(.semibold))
        Text(version)
          .font(.callout)
          .foregroundStyle(.secondary)
          .monospacedDigit()
      }
      Text("Fixes for the small things macOS gets in the way of.")
        .font(.callout)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 320)
      Spacer()
      Text("Free and open source.")
        .font(.caption)
        .foregroundStyle(.tertiary)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
