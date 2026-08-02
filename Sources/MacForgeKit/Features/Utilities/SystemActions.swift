import Foundation

/// `UTIL-12` — Empty the Trash.
@MainActor
public final class EmptyTrash: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-12",
    title: "Empty the Trash",
    blurb: "Empties the Trash without switching to Finder.",
    category: .utilities,
    permissions: [.automation]
  )

  public init() {}

  public func perform() async throws {
    try AppleScriptRunner.run("tell application \"Finder\" to empty trash")
  }
}

/// `UTIL-13` — Eject every ejectable disk.
@MainActor
public final class EjectAllDisks: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-13",
    title: "Eject all disks",
    blurb: "Unmounts every removable and external volume at once.",
    category: .utilities,
    permissions: [.automation]
  )

  private static let source = """
  tell application "Finder"
    eject (every disk whose ejectable is true)
  end tell
  """

  public init() {}

  public func perform() async throws {
    try AppleScriptRunner.run(Self.source)
  }
}

/// `UTIL-15` — Put the displays to sleep without sleeping the Mac.
@MainActor
public final class SleepDisplays: FeatureAction {
  public static let metadata = FeatureMetadata(
    id: "UTIL-15",
    title: "Sleep the displays",
    blurb: "Turns the screens off while everything keeps running.",
    category: .utilities,
    tags: [.highlight]
  )

  public init() {}

  public func perform() async throws {
    try Shell.run("/usr/bin/pmset", ["displaysleepnow"])
  }
}
