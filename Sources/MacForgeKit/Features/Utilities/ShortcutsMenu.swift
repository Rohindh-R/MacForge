import Foundation

/// The user's Shortcuts, as reported by the `shortcuts` command line tool.
///
/// There is no public API for enumerating Shortcuts, but macOS ships a tool that does
/// exactly that.
@MainActor
public enum ShortcutsCatalog {
  private static let toolPath = "/usr/bin/shortcuts"

  /// Every shortcut the user has, in the order the tool reports them.
  ///
  /// - Returns: An empty list if the tool is missing or fails, so a menu built from
  ///   this is simply empty rather than broken.
  public static func allShortcuts() -> [String] {
    guard let output = try? Shell.run(toolPath, ["list"]) else {
      return []
    }
    return output
      .split(separator: "\n")
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
  }

  /// Runs one shortcut by name, optionally against a file selection.
  ///
  /// - Parameter input: Files handed to the shortcut as its input. The tool takes a
  ///   single path, so a multi-file selection runs the shortcut once per file rather
  ///   than silently passing only the first.
  public static func run(_ name: String, input: [URL] = []) throws {
    guard !input.isEmpty else {
      try Shell.run(toolPath, ["run", name])
      return
    }
    for url in input {
      try Shell.run(toolPath, ["run", name, "--input-path", url.path])
    }
  }
}

/// `UTIL-05` — List the user's Shortcuts in the menu bar.
///
/// A tweak rather than an action: it does not do anything itself, it decides whether
/// the menu carries a Shortcuts submenu.
@MainActor
public final class ShortcutsInMenu: Tweak {
  public static let metadata = FeatureMetadata(
    id: "UTIL-05",
    title: "Show Shortcuts in the menu",
    blurb: "Adds your Shortcuts to the MacForge menu bar item so you can run them there.",
    category: .utilities,
    tags: [.highlight]
  )

  public init() {}

  // Nothing to install: the menu reads the enabled state each time it opens, which
  // also means a shortcut added in the Shortcuts app appears without a restart.
  public func activate() throws {}
  public func deactivate() {}
}
