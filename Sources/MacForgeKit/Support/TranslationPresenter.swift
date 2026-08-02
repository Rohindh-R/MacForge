import AppKit
import Foundation

/// Shows the captured text and asks macOS to offer a translation.
///
/// macOS provides the translation sheet, including language choice and model download,
/// so MacForge does not ship its own language list. There is no public AppKit entry
/// point for it, so the text is handed to the system through a text view's own
/// translation support.
///
/// A class rather than an enum because the presented window has to be retained
/// somewhere; without a reference it is deallocated as soon as presentation returns and
/// the sheet never appears.
@MainActor
public final class TranslationPresenter {
  public static let shared = TranslationPresenter()

  private var window: NSWindow?

  private init() {}

  public static func show(_ text: String) {
    shared.present(text)
  }

  private func present(_ text: String) {
    let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 220))
    textView.string = text
    textView.isEditable = false
    textView.isSelectable = true
    textView.selectAll(nil)

    let scroll = NSScrollView(frame: textView.frame)
    scroll.documentView = textView
    scroll.hasVerticalScroller = true

    let panel = NSWindow(
      contentRect: textView.frame,
      styleMask: [.titled, .closable],
      backing: .buffered,
      defer: false
    )
    panel.title = "Captured Text"
    panel.contentView = scroll
    panel.center()
    panel.isReleasedWhenClosed = false
    panel.makeKeyAndOrderFront(nil)
    NSApp.activate()

    window = panel

    // The system decides whether translation is offered for this text and language.
    let selector = Selector(("showTranslationForSelection:"))
    if textView.responds(to: selector) {
      textView.perform(selector, with: nil)
    }
  }
}
