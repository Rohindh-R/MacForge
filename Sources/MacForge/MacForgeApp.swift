import MacForgeKit
import SwiftUI

@main
struct MacForgeApp: App {
  @State private var macForge = MacForge()
  // Drives the menu bar symbol while MEDIA-06 is on.
  @State private var microphone = MicrophoneIndicator.shared
  @State private var updates = UpdateController()
  @State private var prompter = PermissionPrompter()
  @Environment(\.openWindow) private var openWindow

  var body: some Scene {
    Window("MacForge", id: Self.mainWindowID) {
      FeatureListView(macForge: macForge)
        .task {
          macForge.start()
          ServiceProvider.install()
        }
        .onOpenURL { url in
          URLRequestHandler.handle([url])
        }
    }
    .defaultSize(width: 760, height: 560)
    .commands {
      CommandGroup(replacing: .newItem) {}
    }

    Settings {
      SettingsWindow(macForge: macForge, updates: updates, prompter: prompter)
    }

    MenuBarExtra(
      "MacForge",
      systemImage: MicrophoneIndicator.symbolName(
        isWatching: microphone.isWatching,
        isMuted: microphone.isMuted
      )
    ) {
      MenuBarContent(
        macForge: macForge,
        openSettings: { openWindow(id: Self.mainWindowID) },
        updates: updates
      )
    }
  }

  static let mainWindowID = "main"
}
