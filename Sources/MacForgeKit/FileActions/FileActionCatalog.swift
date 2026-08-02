import AppKit
import Foundation

/// Assembles the file action registry and runs actions on behalf of a surface.
///
/// Surfaces call ``run(_:on:)`` and get the clipboard write and error text handled the
/// same way, so the Services menu, the Finder extension, and Shortcuts cannot drift
/// apart in how they behave.
@MainActor
public enum FileActionCatalog {
  public static func makeRegistry() -> FileActionRegistry {
    let registry = FileActionRegistry()

    registry.register(CopyPathAction.self)
    registry.register(CopyFilenameAction.self)
    registry.register(CopyFileURLAction.self)
    registry.register(CopyMarkdownLinkAction.self)
    registry.register(CopyContentsAction.self)
    registry.register(CopyChecksumAction.self)
    registry.register(FileSizeAction.self)
    registry.register(MediaDimensionsAction.self)
    registry.register(FileDatesAction.self)
    registry.register(AppInfoAction.self)
    registry.register(MakeSymlinkAction.self)
    registry.register(ShowSymlinkOriginalAction.self)
    registry.register(NewFolderInsideAction.self)
    registry.register(FlattenFolderAction.self)
    registry.register(MakeExecutableAction.self)
    registry.register(UnquarantineAction.self)
    registry.register(ToggleLockAction.self)
    registry.register(GitGoToRootAction.self)
    registry.register(GitShowOnRemoteAction.self)
    registry.register(IsIdenticalAction.self)
    registry.register(CopyFolderTreeAction.self)
    registry.register(OpenInTerminalAction.self)
    registry.register(OpenInNewWindowAction.self)
    registry.register(NewTextFileAction.self)
    registry.register(UpdateModifiedDateAction.self)
    registry.register(RemoveLocationMetadataAction.self)
    registry.register(RemoveAllMetadataAction.self)
    registry.register(AirDropAction.self)
    registry.register(EmailAction.self)
    registry.register(PrintAction.self)
    registry.register(AppStoreAction.self)
    registry.register(OpenWithAction.self)
    registry.register(DeleteImmediatelyAction.self)
    registry.register(MoveToAction.self)
    registry.register(CopyToAction.self)
    registry.register(CombineFoldersAction.self)
    registry.register(RunShortcutAction.self)
    registry.register(FolderColorAction.self)
    registry.register(ToggleHiddenFilesAction.self)
    registry.register(InvertSelectionAction.self)
    registry.register(OpenFolderWithAction.self)
    registry.register(ShareAction.self)
    registry.register(NewFromTemplateAction.self)
    registry.register(PasteHereAction.self)
    registry.register(ScanCodeInFileAction.self)
    registry.register(CopyURLsAction.self)
    registry.register(OpenURLsAction.self)
    registry.register(IsIdenticalInteractiveAction.self)
    registry.register(CutFilesAction.self)
    registry.register(PasteMoveHereAction.self)

    return registry
  }

  /// The shared registry every surface reads.
  public static let shared = makeRegistry()

  /// Runs an action and applies its outcome.
  ///
  /// Clipboard outcomes are written here rather than by each action, so an action stays
  /// a pure computation and can be tested without touching the pasteboard.
  @discardableResult
  public static func run(_ action: any FileAction, on urls: [URL]) async throws -> String? {
    guard action.accepts(urls) else {
      throw FeatureError.failed(
        reason: "\(type(of: action).title) does not apply to this selection."
      )
    }

    switch try await action.perform(on: urls) {
    case .silent:
      return nil
    case let .clipboard(text):
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
      return text
    case let .message(text):
      return text
    }
  }

  /// Runs the action with the given ID.
  @discardableResult
  public static func run(id: FileActionID, on urls: [URL]) async throws -> String? {
    guard let action = shared.action(id: id) else {
      throw FeatureError.failed(reason: "No file action named \(id.rawValue).")
    }
    return try await run(action, on: urls)
  }
}
