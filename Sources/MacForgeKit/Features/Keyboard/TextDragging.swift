import AppKit
import ApplicationServices
import Foundation

/// Where a mouse event sits in a press-drag-release sequence.
public enum MousePhase: Sendable {
  case down
  case dragged
  case up
}

/// Decides whether a drag is allowed to start.
///
/// Kept apart from the Accessibility lookup so the sequence can be tested without a
/// text field. The part worth testing is that a press landing anywhere but on the
/// selection leaves dragging alone, because selecting text with the mouse is a drag
/// too, and breaking that would be far worse than the clippings this prevents.
public struct TextDragGuard: Sendable {
  private var pressedOnSelection = false

  public init() {}

  /// - Parameter landedOnSelection: Only evaluated on the press, since the answer
  ///   cannot change mid-drag and asking Accessibility on every moved pixel would put
  ///   a round trip in the middle of the pointer.
  public mutating func decide(
    _ phase: MousePhase,
    landedOnSelection: @autoclosure () -> Bool
  ) -> EventDisposition {
    switch phase {
    case .down:
      pressedOnSelection = landedOnSelection()
      // The press itself always goes through, or clicking to place the caret inside
      // a selection would stop working.
      return .pass
    case .dragged:
      return pressedOnSelection ? .swallow : .pass
    case .up:
      pressedOnSelection = false
      return .pass
    }
  }
}

/// Asking macOS what text is selected under a point.
@MainActor
public enum TextSelection {
  /// Whether a screen point falls inside the selected text beneath it.
  ///
  /// Answers `false` for anything it cannot establish — an app that does not implement
  /// the parameterized attribute, a point over no text at all — so that failing to know
  /// leaves the drag alone.
  public static func contains(_ point: CGPoint) -> Bool {
    guard let element = element(at: point),
          let range = selectedRange(of: element),
          !isEmpty(range),
          let bounds = bounds(of: element, range: range)
    else {
      return false
    }
    return bounds.contains(point)
  }

  /// Whether a selection is just a caret rather than any actual text.
  static func isEmpty(_ range: AXValue) -> Bool {
    var unpacked = CFRange()
    AXValueGetValue(range, .cfRange, &unpacked)
    return unpacked.length <= 0
  }

  static func element(at point: CGPoint) -> AXUIElement? {
    var element: AXUIElement?
    let status = AXUIElementCopyElementAtPosition(
      AXUIElementCreateSystemWide(),
      Float(point.x),
      Float(point.y),
      &element
    )
    return status == .success ? element : nil
  }

  static func selectedRange(of element: AXUIElement) -> AXValue? {
    guard let value = AXAccess.value(element, kAXSelectedTextRangeAttribute) else {
      return nil
    }
    return unsafeDowncast(value, to: AXValue.self)
  }

  /// Where a selection sits on screen.
  ///
  /// One rectangle covering every selected line, not one per line: three selected lines
  /// come back as a single box three lines tall. That box also takes in the ragged ends
  /// — the part of the first line before the selection starts, and of the last line
  /// after it stops — so a press in those two corners counts as being on the selection
  /// when it is not. Both are a few characters wide, and the cost is that one drag does
  /// nothing rather than re-selecting, which is worth the alternative of asking for
  /// every line separately on every press.
  static func bounds(of element: AXUIElement, range: AXValue) -> CGRect? {
    var result: CFTypeRef?
    let status = AXUIElementCopyParameterizedAttributeValue(
      element,
      kAXBoundsForRangeParameterizedAttribute as CFString,
      range,
      &result
    )
    guard status == .success, let result else {
      return nil
    }
    var rect = CGRect.zero
    AXValueGetValue(unsafeDowncast(result, to: AXValue.self), .cgRect, &rect)
    return rect
  }
}

/// `KEY-08` — Stop dragging selected text, which is how text clippings get made.
///
/// Dragging a phrase out of a document and onto the desktop leaves a `.textClipping`
/// file behind, which is almost never what was meant — usually the selection was being
/// nudged and the pointer slipped. The press and the release still go through
/// untouched; only the drag in between is dropped.
@MainActor
public final class DisableTextDragging: Tweak {
  public static let metadata = FeatureMetadata(
    id: "KEY-08",
    title: "Stop text dragging",
    blurb: "Prevents dragging selected text, so a slipped pointer no longer leaves a "
      + "text clipping on the desktop.",
    category: .keyboard,
    tags: [.fragile],
    permissions: [.inputMonitoring, .accessibility]
  )

  private static let mask: CGEventMask =
    (1 << CGEventType.leftMouseDown.rawValue)
      | (1 << CGEventType.leftMouseDragged.rawValue)
      | (1 << CGEventType.leftMouseUp.rawValue)

  private var registered = false
  private var guardState = TextDragGuard()

  public init() {}

  public func activate() throws {
    guard !registered else {
      return
    }
    guard AXAccess.isTrusted else {
      throw FeatureError.missingPermission(.accessibility)
    }
    try EventTapService.shared.register(
      id: Self.metadata.id.rawValue,
      mask: Self.mask
    ) { [weak self] event in
      self?.handle(event) ?? .pass
    }
    registered = true
  }

  public func deactivate() {
    guard registered else {
      return
    }
    EventTapService.shared.unregister(id: Self.metadata.id.rawValue)
    registered = false
  }

  private func handle(_ event: TappedEvent) -> EventDisposition {
    guard let phase = Self.phase(of: event.type) else {
      return .pass
    }
    return guardState.decide(
      phase,
      landedOnSelection: TextSelection.contains(event.event.location)
    )
  }

  /// Nothing here touches the main actor, and keeping it off lets the mapping be
  /// checked without a test that has to hop onto it.
  nonisolated static func phase(of type: CGEventType) -> MousePhase? {
    switch type {
    case .leftMouseDown: .down
    case .leftMouseDragged: .dragged
    case .leftMouseUp: .up
    default: nil
    }
  }
}
