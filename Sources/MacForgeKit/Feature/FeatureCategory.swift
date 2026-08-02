import Foundation

/// Top-level grouping for a feature, used to organise the settings UI.
///
/// Mirrors the section structure of `docs/FEATURES.md`.
public enum FeatureCategory: String, CaseIterable, Sendable, Codable {
  case notifications
  case missionControl
  case dock
  case windows
  case apps
  case textCapture
  case media
  case keyboard
  case finder
  case contextMenu
  case services
  case airDrop
  case screenshots
  case utilities
  case appIntegrations
  case systemToggles
  case automation

  /// Position in the settings UI. Declaration order is the display order, and mirrors
  /// the section order of `docs/FEATURES.md`.
  var sortIndex: Int {
    Self.allCases.firstIndex(of: self) ?? 0
  }

  /// Human-readable name shown as a section header.
  public var title: String {
    switch self {
    case .notifications: "Notifications"
    case .missionControl: "Mission Control"
    case .dock: "Dock"
    case .windows: "Window Management"
    case .apps: "App Management"
    case .textCapture: "Text Capture & OCR"
    case .media: "Media & Audio"
    case .keyboard: "Keyboard & Input"
    case .finder: "Finder"
    case .contextMenu: "Finder Context Menu"
    case .services: "Services"
    case .airDrop: "AirDrop"
    case .screenshots: "Screenshots"
    case .utilities: "Utilities"
    case .appIntegrations: "App Integrations"
    case .systemToggles: "System Toggles"
    case .automation: "Automation"
    }
  }

  /// SF Symbol shown beside the category in the sidebar.
  ///
  /// Chosen from the symbols macOS uses for the same thing wherever there is one, so
  /// the list reads like part of the system rather than a set of invented icons.
  public var symbol: String {
    switch self {
    case .notifications: "bell.badge"
    case .missionControl: "square.grid.3x2"
    case .dock: "dock.rectangle"
    case .windows: "macwindow.on.rectangle"
    case .apps: "app.badge.checkmark"
    case .textCapture: "text.viewfinder"
    case .media: "speaker.wave.2"
    case .keyboard: "keyboard"
    case .finder: "folder"
    case .contextMenu: "contextualmenu.and.cursorarrow"
    case .services: "gearshape.2"
    case .airDrop: "airplayaudio"
    case .screenshots: "camera.viewfinder"
    case .utilities: "wrench.and.screwdriver"
    case .appIntegrations: "puzzlepiece.extension"
    case .systemToggles: "switch.2"
    case .automation: "wand.and.rays"
    }
  }
}

public extension FeatureTag {
  /// SF Symbol shown beside the tag in the sidebar.
  var symbol: String {
    switch self {
    case .highlight: "sparkles"
    case .windowsSwitcher: "arrow.left.arrow.right"
    case .fragile: "exclamationmark.triangle"
    case .beta: "testtube.2"
    }
  }
}
