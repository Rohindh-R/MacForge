import Foundation

/// Assembles the app's object graph.
///
/// The single place where features are registered. Adding a feature means adding one
/// line to ``makeRegistry()`` — everything downstream is generated from the registry.
@MainActor
public struct MacForge {
  public let registry: FeatureRegistry
  public let store: SettingsStore
  public let features: FeatureManager
  public let hotkeys: HotkeyManager

  public init(defaults: UserDefaults = .standard) {
    let registry = Self.makeRegistry()
    let store = SettingsStore(defaults: defaults)
    let features = FeatureManager(registry: registry, store: store)
    self.registry = registry
    self.store = store
    self.features = features
    hotkeys = HotkeyManager(registry: registry, features: features)
  }

  /// Every feature MacForge ships. See `docs/FEATURES.md` for the full roadmap.
  public static func makeRegistry() -> FeatureRegistry {
    let registry = FeatureRegistry()
    registerTweaks(in: registry)
    registerActions(in: registry)
    return registry
  }

  /// Persistent behaviours the user switches on and off.
  private static func registerTweaks(in registry: FeatureRegistry) {
    registry.register(tweak: MissionControlWindowActions.self)
    registry.register(tweak: MissionControlArrowKeys.self)
    registry.register(tweak: DimHiddenAppsInDock.self)
    registry.register(tweak: RemoveDockShowDelay.self)
    registry.register(tweak: HideDesktopIcons.self)
    registry.register(tweak: ShowScreenshotThumbnail.self)
    registry.register(tweak: HidePointerInScreenshots.self)
    registry.register(tweak: UseStandardFunctionKeys.self)
    registry.register(tweak: HideDesktopWidgets.self)
    registry.register(tweak: KeepAwake.self)
    registry.register(tweak: DisableHotCorners.self)
    registry.register(tweak: CenterPointerOnWake.self)
    registry.register(tweak: NewFinderWindowOnActivate.self)
    registry.register(tweak: AutoClearClipboard.self)
    registry.register(tweak: LimitVolumeOnWake.self)
    registry.register(tweak: ArchiveOldDownloads.self)
    registry.register(tweak: ArchiveOldScreenshots.self)
    registry.register(tweak: LowercaseDownloadExtensions.self)
    registry.register(tweak: HideInactiveApps.self)
    registry.register(tweak: QuitInactiveApps.self)
    registry.register(tweak: AutoOpenCalendarInvites.self)
    registry.register(tweak: CopyScreenshotsToClipboard.self)
    registry.register(tweak: ShortcutsInMenu.self)
    registry.register(tweak: OfferToInstallFromDMG.self)
    registry.register(tweak: MicrophoneIndicator.self)
    registry.register(tweak: UnminimizeOnActivate.self)
    registry.register(tweak: FinderCutAndPaste.self)
    registry.register(tweak: FinderDeleteKeys.self)
    registry.register(tweak: FinderReturnOpens.self)
    registry.register(tweak: FinderNewTextFileKey.self)
    registry.register(tweak: SafariDeleteNavigation.self)
    registry.register(tweak: GuardQuitShortcut.self)
    registry.register(tweak: GuardCloseShortcut.self)
    registry.register(tweak: DisableAppSwitcher.self)
    registry.register(tweak: HyperKey.self)
    registry.register(tweak: MuteMicWhileTyping.self)
    registry.register(tweak: CatMode.self)
    registry.register(tweak: CleaningMode.self)
    registry.register(tweak: RouteMediaKeys.self)
    registry.register(tweak: PreciseMediaKeys.self)
    registry.register(tweak: HidePointerWhenIdle.self)
    registry.register(tweak: FinderQuitClosesWindows.self)
    registry.register(tweak: FinderReopenClosedTab.self)
    registry.register(tweak: FinderPasteAsFile.self)
    registry.register(tweak: MenuBarScrollControls.self)
    registry.register(tweak: FinderMiddleClickOpensTab.self)
    registry.register(tweak: ShortcutFeedbackSound.self)
    registry.register(tweak: FileAirDropArrivals.self)
    registry.register(tweak: AutoSelectAirDropTarget.self)
    registry.register(tweak: OverrideMapsLanguage.self)
    registry.register(tweak: InstantSpaceSwitching.self)
    registry.register(tweak: HiddenAccentColor.self)
    registry.register(tweak: DockClickBehaviours.self)
    registry.register(tweak: PoofOnWindowClose.self)
    registry.register(tweak: DismissShortcutsBanners.self)
    registry.register(tweak: ConditionalSoundIcon.self)
    registry.register(tweak: PreventDockOnHover.self)
    registry.register(tweak: FinderDockIconBehaviours.self)
    registry.register(tweak: DisableTextDragging.self)
  }

  /// One-shot commands, each of which gets a menu entry and a hotkey slot.
  private static func registerActions(in registry: FeatureRegistry) {
    registry.register(action: ToggleDarkMode.self)
    registry.register(action: ClearClipboard.self)
    registry.register(action: EmptyTrash.self)
    registry.register(action: EjectAllDisks.self)
    registry.register(action: SleepDisplays.self)
    registry.register(action: QuitAllApps.self)
    registry.register(action: QuitAllAppsExceptFrontmost.self)
    registry.register(action: ToggleMuteOutput.self)
    registry.register(action: ToggleMuteMicrophone.self)
    registry.register(action: CycleAudioOutput.self)
    registry.register(action: CycleAudioInput.self)
    registry.register(action: ToggleTerminal.self)
    registry.register(action: CopyMailMessageLink.self)
    registry.register(action: CopyNoteLink.self)
    registry.register(action: ToggleFinder.self)
    registry.register(action: CaptureText.self)
    registry.register(action: CaptureAndTranslateText.self)
    registry.register(action: ScanCode.self)
    registry.register(action: PickColor.self)
    registry.register(action: MinimizeAllWindows.self)
    registry.register(action: MinimizeAllExceptFrontmost.self)
    registry.register(action: MinimizeOtherWindowsOfApp.self)
    registry.register(action: UnminimizeAllWindows.self)
    registry.register(action: HideAllWindows.self)
    registry.register(action: IsolateWindow.self)
    registry.register(action: FillWindowToScreen.self)
    registry.register(action: HideAppInsteadOfMinimizing.self)
    registry.register(action: ShowDesktop.self)
    registry.register(action: ResetPrivacyPermissions.self)
    registry.register(action: ExportAppSettings.self)
    registry.register(action: LaunchChosenApp.self)
    registry.register(action: MoveFinderSelection.self)
    registry.register(action: ToggleGrayscale.self)
    registry.register(action: ToggleNightShift.self)
    registry.register(action: ToggleTrueTone.self)
    registry.register(action: ToggleLowPowerMode.self)
    registry.register(action: ToggleStageManager.self)
    registry.register(action: ClearNotifications.self)
    registry.register(action: ClickTopNotification.self)
    registry.register(action: KeyboardShortcutInspector.self)
    registry.register(action: SetDefaultBrowser.self)
    registry.register(action: KeyboardBrightnessUp.self)
    registry.register(action: KeyboardBrightnessDown.self)
    registry.register(action: FlushDNSCache.self)
    registry.register(action: AddDockSpacer.self)
    registry.register(action: ShowPasswordsMenuBar.self)
    registry.register(action: ShowWeatherMenuBar.self)
    registry.register(action: ShowNowPlayingMenuBar.self)
  }

  /// Activates enabled tweaks and binds action hotkeys. Call once, after launch.
  public func start() {
    // The blocking modes swallow every event, so the only way out is the escape
    // sequence they watch for; it needs a way to reach the manager.
    let features = features
    let routes = InputBlockingEscapeRoutes.shared
    routes.turnOffCatMode = { features.setEnabled(false, for: CatMode.metadata.id) }
    routes.turnOffCleaningMode = { features.setEnabled(false, for: CleaningMode.metadata.id) }

    features.synchronize()
    hotkeys.bindAll()
  }

  /// Tears down active tweaks and hotkeys. Call on termination.
  public func stop() {
    hotkeys.unbindAll()
    features.deactivateAll()
  }
}
