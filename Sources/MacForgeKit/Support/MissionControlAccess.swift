import AppKit
import ApplicationServices
import Foundation

/// A window as it appears somewhere, either as a Mission Control tile or as itself.
///
/// A tile and the window it depicts have only two things in common — what they are
/// called and what shape they are — so one type describes both sides of the match.
public struct WindowShape: Equatable, Sendable {
  public let title: String
  public let frame: CGRect

  public init(title: String, frame: CGRect) {
    self.title = title
    self.frame = frame
  }

  /// Width over height. A tile is a scaled copy of its window, so this survives.
  public var aspect: Double {
    guard frame.height > 0 else {
      return 0
    }
    return Double(frame.width / frame.height)
  }

  public var centre: CGPoint {
    CGPoint(x: frame.midX, y: frame.midY)
  }
}

/// Working out which real window each Mission Control tile stands for.
///
/// Mission Control gives a tile a title and a position and nothing else — no window
/// number, no process. So a tile has to be matched back to a window by what it looks
/// like, and the matching has to be careful, because acting on the wrong window means
/// quitting an app the user never pointed at.
public enum MissionControlMatching {
  /// One possible answer, before the answers compete with each other.
  private struct Pairing {
    let tile: Int
    let window: Int
    let score: Double
  }

  /// How far two aspect ratios may differ before they say nothing about each other.
  static let aspectTolerance = 0.25

  /// The weakest match that may still be acted on.
  ///
  /// Set just above what shape alone can earn, so a pairing always rests on the title.
  /// Two windows of the same proportions are common — every maximised window on a Mac
  /// has the same shape — and doing nothing is far better than closing the wrong one.
  static let minimumScore = 0.4

  /// A title with leading and trailing decoration removed.
  ///
  /// Apps animate spinners and unsaved-changes dots into their title bars, so a tile
  /// and its window can disagree about the first character while naming the same
  /// window. Everything either side of the actual words is dropped.
  static func normalised(_ title: String) -> String {
    title.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
  }

  /// How strongly a tile and a window look like the same window, from 0 to 1.
  static func score(tile: WindowShape, window: WindowShape) -> Double {
    let tileTitle = normalised(tile.title)
    let windowTitle = normalised(window.title)

    var score = shapeScore(tile: tile, window: window)
    guard !tileTitle.isEmpty, !windowTitle.isEmpty else {
      return score
    }

    if tileTitle == windowTitle {
      score += 0.7
    } else if windowTitle.hasPrefix(tileTitle) || tileTitle.hasPrefix(windowTitle) {
      // Mission Control labels some windows with less than the window itself carries:
      // a Notes window titled "Notes – 73 notes" is tiled as plain "Notes".
      score += 0.4
    }
    return score
  }

  /// Aspect closeness, worth nothing when the shapes are unrelated and 0.3 when equal.
  static func shapeScore(tile: WindowShape, window: WindowShape) -> Double {
    let difference = abs(tile.aspect - window.aspect)
    guard difference < aspectTolerance else {
      return 0
    }
    return 0.3 * (1 - difference / aspectTolerance)
  }

  /// Pairs each tile with at most one window.
  ///
  /// Solved across all the tiles at once rather than one at a time, because the other
  /// tiles are evidence: a window already claimed by an exact title match is no longer
  /// a candidate for a tile that merely resembles it.
  ///
  /// - Returns: For each tile, the index of its window in `windows`, or `nil` when
  ///   nothing matched it well enough to act on.
  public static func assign(tiles: [WindowShape], windows: [WindowShape]) -> [Int?] {
    var pairs: [Pairing] = []
    for (tileIndex, tile) in tiles.enumerated() {
      for (windowIndex, window) in windows.enumerated() {
        let score = score(tile: tile, window: window)
        if score >= minimumScore {
          pairs.append(Pairing(tile: tileIndex, window: windowIndex, score: score))
        }
      }
    }

    // Strongest pairings claim their window first. Ties break on index so that the
    // same screen always produces the same answer.
    pairs.sort {
      if $0.score != $1.score {
        return $0.score > $1.score
      }
      if $0.tile != $1.tile {
        return $0.tile < $1.tile
      }
      return $0.window < $1.window
    }

    var result = [Int?](repeating: nil, count: tiles.count)
    var claimed = Set<Int>()
    for pair in pairs where result[pair.tile] == nil && !claimed.contains(pair.window) {
      result[pair.tile] = pair.window
      claimed.insert(pair.window)
    }
    return result
  }
}

/// Which way an arrow key points.
public enum SpatialDirection: Sendable {
  case up
  case down
  case left
  case right
}

public extension SpatialDirection {
  /// The direction an arrow key means, if it is one.
  static func forKeyCode(_ keyCode: Int64) -> SpatialDirection? {
    switch keyCode {
    case KeyCode.upArrow: .up
    case KeyCode.downArrow: .down
    case KeyCode.leftArrow: .left
    case KeyCode.rightArrow: .right
    default: nil
    }
  }
}

/// Choosing the next tile when an arrow key is pressed.
public enum SpatialNavigation {
  /// How much more a sideways step costs than a step along the arrow.
  ///
  /// Without this, pressing Right from the left of a row picks whichever tile happens
  /// to be closest as the crow flies, which is often the one diagonally below.
  static let driftPenalty = 2.0

  /// The tile to move to from a point.
  ///
  /// Any tile at all in the direction pressed will do, rather than only those within
  /// some cone of it. Mission Control lays tiles out in rows of differing heights that
  /// do not line up, so a stricter rule leaves tiles that cannot be reached by keyboard
  /// at all. Moving somewhere slightly off the axis is a smaller cost than that.
  ///
  /// - Returns: The index of the chosen tile, or `nil` when there is nothing that way.
  public static func neighbour(
    from origin: CGPoint,
    tiles: [WindowShape],
    direction: SpatialDirection
  ) -> Int? {
    var bestIndex: Int?
    var bestCost = Double.infinity
    for (index, tile) in tiles.enumerated() {
      guard let cost = cost(from: origin, to: tile.centre, direction: direction),
            cost < bestCost
      else {
        continue
      }
      bestIndex = index
      bestCost = cost
    }
    return bestIndex
  }

  /// What it costs to move to a point, or `nil` if it is not in that direction at all.
  static func cost(
    from origin: CGPoint,
    to target: CGPoint,
    direction: SpatialDirection
  ) -> Double? {
    // Screen coordinates put the origin at the top, so up means a smaller y.
    let along: Double
    let across: Double
    switch direction {
    case .left:
      along = Double(origin.x - target.x)
      across = Double(abs(origin.y - target.y))
    case .right:
      along = Double(target.x - origin.x)
      across = Double(abs(origin.y - target.y))
    case .up:
      along = Double(origin.y - target.y)
      across = Double(abs(origin.x - target.x))
    case .down:
      along = Double(target.y - origin.y)
      across = Double(abs(origin.x - target.x))
    }

    guard along > 1 else {
      return nil
    }
    return along + across * driftPenalty
  }

  /// The tile nearest a point in any direction, for the first press of an arrow key
  /// when the pointer is resting on empty space.
  public static func nearest(to origin: CGPoint, tiles: [WindowShape]) -> Int? {
    tiles.indices.min {
      distance(origin, tiles[$0].centre) < distance(origin, tiles[$1].centre)
    }
  }

  static func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> Double {
    let dx = Double(lhs.x - rhs.x)
    let dy = Double(lhs.y - rhs.y)
    return (dx * dx + dy * dy).squareRoot()
  }
}

/// Reading Mission Control's own view of the screen.
///
/// Mission Control is drawn by the Dock, and it publishes every tile as an
/// accessibility element with a title and a frame. That is the whole interface — there
/// is no API — but it is enough to say what the pointer is over.
@MainActor
public enum MissionControlAccess {
  /// The identifier the Dock gives the group holding the window tiles.
  static let windowsIdentifier = "mc.windows"

  /// Whether Mission Control is on screen right now.
  public static var isShowing: Bool {
    tileGroup() != nil
  }

  /// Every tile, as pure geometry.
  public static func tiles() -> [WindowShape] {
    tileElements().map(\.shape)
  }

  /// Every tile with the element behind it, for pressing.
  static func tileElements() -> [(shape: WindowShape, element: AXUIElement)] {
    guard let group = tileGroup(),
          let children = AXAccess.value(group, kAXChildrenAttribute) as? [AXUIElement]
    else {
      return []
    }
    return children.map { element in
      (
        WindowShape(
          title: AXAccess.string(element, kAXTitleAttribute) ?? "",
          frame: AXAccess.frame(element)
        ),
        element
      )
    }
  }

  /// The tile under a screen point, if any.
  public static func tileIndex(at point: CGPoint) -> Int? {
    tiles().firstIndex { $0.frame.contains(point) }
  }

  /// Opens the window a tile stands for, as clicking the tile would.
  @discardableResult
  public static func press(tileAt index: Int) -> Bool {
    let elements = tileElements()
    guard elements.indices.contains(index) else {
      return false
    }
    return AXUIElementPerformAction(elements[index].element, kAXPressAction as CFString)
      == .success
  }

  /// The real window a tile depicts.
  ///
  /// - Returns: `nil` when nothing on screen resembles the tile closely enough to be
  ///   worth acting on.
  public static func window(forTileAt index: Int) -> AXWindow? {
    let tiles = tiles()
    guard tiles.indices.contains(index) else {
      return nil
    }
    let candidates = AXAccess.everyVisibleWindow()
    let shapes = candidates.map { WindowShape(title: $0.title, frame: $0.frame) }

    guard let match = MissionControlMatching.assign(tiles: tiles, windows: shapes)[index] else {
      return nil
    }
    return candidates[match]
  }

  /// The Dock's group of window tiles, present only while Mission Control is showing.
  private static func tileGroup() -> AXUIElement? {
    guard let dock = NSWorkspace.shared.runningApplications
      .first(where: { $0.bundleIdentifier == "com.apple.dock" })
    else {
      return nil
    }
    return search(
      AXUIElementCreateApplication(dock.processIdentifier),
      for: windowsIdentifier,
      depth: 0
    )
  }

  /// Depth is capped because the Dock's tree is shallow and a runaway walk would sit
  /// in the middle of the keyboard path.
  private static func search(
    _ element: AXUIElement,
    for identifier: String,
    depth: Int
  ) -> AXUIElement? {
    if AXAccess.string(element, "AXIdentifier") == identifier {
      return element
    }
    guard depth < 6,
          let children = AXAccess.value(element, kAXChildrenAttribute) as? [AXUIElement]
    else {
      return nil
    }
    for child in children {
      if let hit = search(child, for: identifier, depth: depth + 1) {
        return hit
      }
    }
    return nil
  }
}
