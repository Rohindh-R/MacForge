import Foundation
import Testing
@testable import MacForgeKit

/// Matching Mission Control's tiles back to the windows they depict.
///
/// The cases here are all taken from a real screen, because the ways this goes wrong
/// are not the ways you would guess: titles that agree, titles that nearly agree, and
/// windows that resemble each other closely enough to be swapped.
struct MissionControlMatchingTests {
  /// A tile or window of a given name and shape. Absolute size never matters — Mission
  /// Control scales tiles by row — so the numbers here are only ever proportions.
  private func shape(_ title: String, _ width: CGFloat, _ height: CGFloat) -> WindowShape {
    WindowShape(title: title, frame: CGRect(x: 0, y: 0, width: width, height: height))
  }

  @Test func matchesWindowsWithIdenticalTitles() {
    let tiles = [shape("Spotify Premium", 394, 247), shape("Accessibility", 188, 227)]
    let windows = [shape("Accessibility", 723, 870), shape("Spotify Premium", 1512, 948)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [1, 0])
  }

  @Test func matchesWhenMissionControlShortensTheTitle() {
    // Notes is tiled as "Notes" while the window itself is "Notes – 73 notes".
    let tiles = [shape("Notes", 394, 247)]
    let windows = [shape("Notes – 73 notes", 1512, 948)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [0])
  }

  @Test func matchesThroughAnAnimatedTitleBarSpinner() {
    // Warp spins a braille character in its title, so the tile was captured on a
    // different frame of the animation than the window reports now.
    let tiles = [shape("⠂ Add remote origin to MacForge", 394, 247)]
    let windows = [shape("⠐ Add remote origin to MacForge", 1512, 948)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [0])
  }

  /// The case that would have quit the Finder.
  ///
  /// A menu bar app's window was tiled as "Settings" while the only similarly shaped
  /// window on offer was the Finder's untitled desktop. Shape alone must never be
  /// enough, because closing or quitting the wrong window cannot be undone.
  @Test func refusesToMatchOnShapeAlone() {
    let tiles = [shape("Settings", 190, 125)]
    let windows = [shape("", 1512, 982)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [nil])
  }

  @Test func refusesAWindowOfTheSameShapeAndADifferentName() {
    let tiles = [shape("Downloads", 394, 247)]
    let windows = [shape("Documents", 1512, 948)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [nil])
  }

  /// Every maximised window on a Mac is the same shape, so shape cannot separate them
  /// and the titles have to carry the whole match.
  @Test func separatesWindowsThatAreTheSameShape() {
    let tiles = [
      shape("Cliq - Foodhub", 394, 247),
      shape("Features", 394, 247),
      shape("Spotify Premium", 394, 247)
    ]
    let windows = [
      shape("Features", 1512, 948),
      shape("Spotify Premium", 1512, 948),
      shape("Cliq - Foodhub", 1512, 948)
    ]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [2, 0, 1])
  }

  /// An exact match must outbid a merely-plausible one for the same window, whichever
  /// order the tiles happen to arrive in.
  @Test func exactMatchesClaimTheirWindowFirst() {
    let tiles = [shape("Notes", 394, 247), shape("Notes – 73 notes", 394, 247)]
    let windows = [shape("Notes – 73 notes", 1512, 948)]

    let assignment = MissionControlMatching.assign(tiles: tiles, windows: windows)

    #expect(assignment == [nil, 0])
  }

  @Test func neverGivesOneWindowToTwoTiles() {
    let tiles = [shape("Untitled", 394, 247), shape("Untitled", 394, 247)]
    let windows = [shape("Untitled", 1512, 948)]

    let assignment = MissionControlMatching.assign(tiles: tiles, windows: windows)

    #expect(assignment.compactMap(\.self).count == 1)
  }

  @Test func leavesTilesUnmatchedWhenNoWindowsAreOffered() {
    let tiles = [shape("Anything", 394, 247)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: []) == [nil])
  }

  @Test func handlesNothingOnScreen() {
    #expect(MissionControlMatching.assign(tiles: [], windows: []).isEmpty)
  }

  @Test func twoUntitledWindowsMatchNothing() {
    // Neither side has a title to go on, and shape alone is not enough.
    let tiles = [shape("", 394, 247)]
    let windows = [shape("", 1512, 948)]

    #expect(MissionControlMatching.assign(tiles: tiles, windows: windows) == [nil])
  }

  @Test func aZeroHeightShapeDoesNotDivideByZero() {
    let flat = WindowShape(title: "Flat", frame: CGRect(x: 0, y: 0, width: 100, height: 0))

    #expect(flat.aspect == 0)
    #expect(MissionControlMatching.assign(tiles: [flat], windows: [flat]) == [0])
  }

  @Test func titleNormalisationStripsDecorationFromBothEnds() {
    #expect(MissionControlMatching.normalised("⠂ Add remote") == "Add remote")
    #expect(MissionControlMatching.normalised("• Untitled •") == "Untitled")
    #expect(MissionControlMatching.normalised("Notes – 73 notes") == "Notes – 73 notes")
    #expect(MissionControlMatching.normalised("– — •").isEmpty)
  }
}

/// Stepping between tiles with the arrow keys.
struct SpatialNavigationTests {
  /// Screen coordinates put the origin at the top left, so "up" is a smaller y.
  private func tile(x: CGFloat, y: CGFloat) -> WindowShape {
    WindowShape(title: "", frame: CGRect(x: x, y: y, width: 100, height: 100))
  }

  /// A grid: 0 1 on the top row, 2 3 below it.
  private var grid: [WindowShape] {
    [
      tile(x: 0, y: 0), tile(x: 200, y: 0),
      tile(x: 0, y: 200), tile(x: 200, y: 200)
    ]
  }

  private var topLeft: CGPoint {
    grid[0].centre
  }

  @Test func movesRightAlongARow() {
    #expect(SpatialNavigation.neighbour(from: topLeft, tiles: grid, direction: .right) == 1)
  }

  @Test func movesDownAColumn() {
    #expect(SpatialNavigation.neighbour(from: topLeft, tiles: grid, direction: .down) == 2)
  }

  @Test func stopsAtTheEdge() {
    #expect(SpatialNavigation.neighbour(from: topLeft, tiles: grid, direction: .up) == nil)
    #expect(SpatialNavigation.neighbour(from: topLeft, tiles: grid, direction: .left) == nil)
  }

  /// The whole reason drifting sideways is penalised.
  ///
  /// These are the proportions Mission Control really lays out — rows of wide tiles,
  /// offset from each other. The tile on the next row is nearer as the crow flies, so
  /// without the penalty Right from the top left would drop a row instead of moving
  /// along it.
  @Test func prefersTheSameRowOverACloserDiagonal() {
    let wide = { (x: CGFloat, y: CGFloat) in
      WindowShape(title: "", frame: CGRect(x: x, y: y, width: 394, height: 247))
    }
    let tiles = [wide(20, 112), wide(460, 112), wide(300, 400)]

    #expect(SpatialNavigation
      .neighbour(from: tiles[0].centre, tiles: tiles, direction: .right) == 1)
  }

  @Test func neverSelectsWhereItAlreadyIs() {
    let single = [tile(x: 0, y: 0)]

    for direction in [SpatialDirection.up, .down, .left, .right] {
      #expect(SpatialNavigation.neighbour(
        from: single[0].centre, tiles: single, direction: direction
      ) == nil)
    }
  }

  @Test func nearestFindsSomethingFromEmptySpace() {
    #expect(SpatialNavigation.nearest(to: CGPoint(x: 260, y: 240), tiles: grid) == 3)
  }

  @Test func nearestHandlesNoTiles() {
    #expect(SpatialNavigation.nearest(to: .zero, tiles: []) == nil)
  }

  @Test func arrowKeysMapToDirections() {
    #expect(SpatialDirection.forKeyCode(KeyCode.upArrow) == .up)
    #expect(SpatialDirection.forKeyCode(KeyCode.downArrow) == .down)
    #expect(SpatialDirection.forKeyCode(KeyCode.leftArrow) == .left)
    #expect(SpatialDirection.forKeyCode(KeyCode.rightArrow) == .right)
    #expect(SpatialDirection.forKeyCode(KeyCode.letterW) == nil)
  }

  @Test func commandKeysMapToWindowOperations() {
    #expect(MissionControlOperation.forKeyCode(KeyCode.letterW) == .close)
    #expect(MissionControlOperation.forKeyCode(KeyCode.letterM) == .minimize)
    #expect(MissionControlOperation.forKeyCode(KeyCode.letterH) == .hideApp)
    #expect(MissionControlOperation.forKeyCode(KeyCode.letterQ) == .quitApp)
    #expect(MissionControlOperation.forKeyCode(KeyCode.escape) == nil)
  }
}
