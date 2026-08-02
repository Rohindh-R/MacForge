# MacForge — Feature Checklist

The scope MacForge is built to cover: **210 discrete features**, each one an everyday piece
of macOS friction that has a fix macOS itself does not offer.

This file is the progress tracker. Tick items as they ship. See [PLAN.md](PLAN.md) for the
architecture and the order we build them in.

## Feasibility tiers

| Tier | Meaning | Risk |
|------|---------|------|
| **A** | Public API or a documented `defaults` domain. Write it and it works. | Low |
| **B** | Accessibility API (`AXUIElement`). Works, but needs permission and per-app quirk handling. | Medium |
| **C** | `CGEventTap` key/mouse interception. Needs Input Monitoring; breaks against apps that block input reading. | Medium |
| **D** | Private/undocumented API or reverse-engineered behavior. Can break on any macOS point release. Confirmed working on macOS 26.5 where ticked. | High |
| **E** | No known reliable approach. Needs a spike before we commit to it. | Unknown |

Tier is an estimate. Each one gets confirmed by a spike before the feature is scheduled.

## Not features

**Highlights**, **All**, and **For Windows switchers** are filtered views over the same feature
set, not extra features. They are tag filters in the settings UI (`CORE-08`). Do not implement
them as separate code paths.

A custom URL scheme is not on this list as a feature in its own right. `macforge://` exists
because the Finder Sync extension is forced to run sandboxed and needs a way to talk to the
host app (`CORE-11`), which is an implementation detail rather than something a user asks for.

---

## Notifications

- [x] `NOTIF-01` Clear all notifications via keyboard shortcut or menu — **D**
- [x] `NOTIF-02` Click the top visible notification via keyboard shortcut — **D**

## Mission Control

- [x] `MC-01` Close windows from within Mission Control — **D** *(the Dock publishes Mission Control's tiles as accessibility elements with titles and frames under `mc.windows`; a tile is matched back to its window by name and shape)*
- [x] `MC-02` Minimize windows from within Mission Control — **D** *(same tile lookup as `MC-01`)*
- [x] `MC-03` Hide apps from within Mission Control — **D** *(same tile lookup as `MC-01`)*
- [x] `MC-04` Quit apps from within Mission Control — **D** *(same tile lookup as `MC-01`)*
- [x] `MC-05` Navigate windows with arrow keys in Mission Control — **D** *(Mission Control draws no selection and answers to no arrow key, so MacForge draws its own highlight in a window above it)*

## Dock

- [x] `DOCK-01` Clicking an active app's Dock icon hides the app — **D**
- [x] `DOCK-02` Clicking an active app's Dock icon minimizes its windows — **D**
- [x] `DOCK-03` Clicking an active app's Dock icon cycles its windows — **D**
- [x] `DOCK-04` Middle-click a running app for the same actions, plus quit — **D**
- [x] `DOCK-05` Unminimize an app's windows (all, or just one) when it is activated — **B**
- [x] `DOCK-06` Fill the window to the screen instead of entering fullscreen — **B** *(ships as a shortcut, not as a change to the green button: intercepting a click on the traffic lights means swallowing left clicks near every window's title bar, and getting the hit test wrong there breaks closing windows)*
- [x] `DOCK-07` Hide the app instead of minimizing the window — **B** *(ships as a shortcut, for the same reason as `DOCK-06`)*
- [x] `DOCK-08` Clicking a Dock folder reveals it in Finder instead of showing its contents — **D**
- [x] `DOCK-09` Add Dock spacers — **A**
- [x] `DOCK-10` Shift-click a running app in the Dock to open a new window — **D** *(beta)*
- [x] `DOCK-11` Dim the icons of hidden apps in the Dock — **A**
- [x] `DOCK-12` Prevent the Dock from showing when the mouse hits the screen edge — **D**
- [x] `DOCK-13` Disable the delay before the Dock shows — **A**

## Window management

- [x] `WIN-01` Hide all windows (boss mode) — **B**
- [x] `WIN-02` Isolate window (one window, zero distractions) — **B**
- [x] `WIN-03` Minimize all windows — **B**
- [x] `WIN-04` Minimize all windows except the frontmost — **B**
- [x] `WIN-05` Minimize all windows of the active app except the frontmost — **B**
- [x] `WIN-06` Unminimize all windows across all apps — **B**
- [x] `WIN-07` Prevent accidental window closing for chosen apps — **C**
- [x] `WIN-08` Show the poof animation when closing a window — **D**

## App management

- [x] `APP-01` Automatically quit apps after inactivity — **A**
- [x] `APP-02` Automatically hide apps after inactivity — **A**
- [x] `APP-03` Prevent accidental quit via ⇧⌘Q — **C**
- [x] `APP-04` Prevent accidental quit — require double-tap Q — **C**
- [x] `APP-05` Prevent accidental quit — require press-and-hold — **C**
- [x] `APP-06` Launch any app with a global keyboard shortcut — **A**
- [x] `APP-07` Auto-dismiss the Shortcuts "Running your automation" notification — **D**
- [x] `APP-08` Quit all apps (menu action and shortcut) — **A**
- [x] `APP-09` Quit all apps except the frontmost — **A**
- [x] `APP-10` Disable the ⌘Tab app switcher — **C**

## Text capture & OCR

- [x] `OCR-01` Capture text from anywhere on screen — **A**
- [x] `OCR-02` Capture and translate text from anywhere on screen — **A**
- [x] `OCR-03` Scan QR codes and barcodes from screen or clipboard — **A**

## Media & audio

- [x] `MEDIA-01` Prevent Music from auto-opening on Play/Pause — **C**
- [x] `MEDIA-02` Route media keys to a chosen app (Music, Podcasts, Spotify) — **C**
- [ ] `MEDIA-03` Mute Quick Look video previews — **D** *(spiked: the Quick Look panel belongs to the Finder and publishes only close, full screen, and share — no transport or volume control — and no `com.apple.finder` key covers preview audio)*
- [x] `MEDIA-04` Play a sound when a specified keyboard shortcut fires — **A**
- [x] `MEDIA-05` Mute the microphone while typing — **C**
- [x] `MEDIA-06` Menu bar icon showing microphone mute state — **A**
- [x] `MEDIA-07` Cycle audio output devices — **A**
- [x] `MEDIA-08` Cycle audio input devices — **A**
- [ ] `MEDIA-09` Show input devices in the Sound menu bar item — **D** *(spiked: Control Centre keeps input devices behind `isAudioInputDeviceOn`, an internal state with no preference key, and the Sound item exposes no Accessibility way in)*
- [x] `MEDIA-10` Only show the sound menu bar icon when muted (or unmuted) — **D**
- [x] `MEDIA-11` Limit output volume after waking or unlocking — **A**

## Keyboard & input

- [x] `KEY-01` Hyper key — remap Caps Lock to ⌃⌥⇧⌘ — **C** *(`hidutil` maps one key to one key; synthesising four modifiers needs the event tap)*
- [ ] `KEY-02` Trigger specific Spotlight tabs with shortcuts — **D** *(spiked: `com.apple.symbolichotkeys` carries entries for Spotlight and Finder search only; the newer Spotlight tabs have no hotkey identifier of their own)*
- [x] `KEY-03` Keyboard Shortcut Inspector — show which app owns a global hotkey — **D**
- [ ] `KEY-04` Simulate middle-click with a trackpad gesture — **D** *(counting fingers on a trackpad needs the private MultitouchSupport framework; `CGEvent` reports scroll deltas but not touch count)*
- [x] `KEY-05` Adjust volume with a trackpad gesture — **C**
- [x] `KEY-06` Adjust display brightness with a trackpad gesture — **C**
- [ ] `KEY-07` Remove the Caps Lock activation delay — **D** *(`hidutil` can set `CapsLockDelayOverride` but cannot unset it, so the change cannot be cleanly undone without a logout)*
- [x] `KEY-08` Prevent text clippings by disabling text dragging — **B** *(a press is on the selection when `AXBoundsForRange` says so, which is what separates dragging text out from selecting it in the first place)*
- [x] `KEY-09` Control keyboard brightness with shortcuts — **D**
- [x] `KEY-10` Make brightness and volume key steps more precise — **C**
- [x] `KEY-11` Toggle function keys — **A**

## Finder behavior

- [x] `FIND-01` Move files by cut (⌘X) and paste (⌘V) — **C**
- [x] `FIND-02` Open files with Return; rename with ⇧Return or F2 — **C**
- [x] `FIND-03` Reopen the last closed tab with ⇧⌘T — **C**
- [x] `FIND-04` New text file with ⌥N — **C**
- [x] `FIND-05` Move to trash with ⌫ instead of ⌘⌫ — **C**
- [x] `FIND-06` Go back to the previous folder with ⌫ — **C**
- [x] `FIND-07` Paste an image or plain text as a file with ⌘V — **C**
- [x] `FIND-08` Middle-click sidebar items to open in a new tab — **C**
- [ ] `FIND-09` Auto-adjust column widths to filenames in column view — **D** *(spiked: `AXBrowser id=ColumnView` publishes each column as a scroll area with no width attribute and no resize action, the dividers are not in the tree at all, and `ColumnViewOptions.ColumnWidth` is one number for every column that only takes effect in new windows)*
- [x] `FIND-10` Invert selection — **B**
- [x] `FIND-11` Move or copy selected files via keyboard shortcut — **A**
- [x] `FIND-12` Open a new window when activating Finder with no windows — **A**
- [x] `FIND-13` Make ⌘Q close all Finder windows — **C**
- [x] `FIND-14` Customize what clicking the Finder Dock icon does — **C** *(the Dock item is identified by subrole and owning bundle rather than its title, which is localised)*
- [x] `FIND-15` Toggle Finder with a keyboard shortcut (visor mode) — **A**
- [x] `FIND-16` Launch an alternative app when clicking the Finder Dock icon — **C** *(the second behaviour of `FIND-14`)*
- [ ] `FIND-17` Add Finder sidebar spacers — **D** *(spiked: the sidebar lives in `com.apple.LSSharedFileList.FavoriteItems.sfl4`, a keyed archive of bookmarks with no divider item type — the only imitation is a folder named with blank characters, which is a decoy rather than a spacer)*

## Finder context menu

All items below ship inside one Finder Sync extension (`CORE-11`). Unavailable in iCloud, Dropbox,
and OneDrive folders — macOS blocks third-party Finder Sync extensions there. That is a platform
limit, not a bug to fix.

- [x] `CTX-01` New Text File — **A**
- [x] `CTX-02` New From Template — **A**
- [x] `CTX-03` Open in New Window — **A**
- [x] `CTX-04` Image/Video Dimensions — **A**
- [x] `CTX-05` File Size — **A**
- [x] `CTX-06` Date Created / Modified / Added — **A**
- [x] `CTX-07` Copy Path — **A**
- [x] `CTX-08` Copy Filename — **A**
- [x] `CTX-09` Copy File URL — **A**
- [x] `CTX-10` Copy Markdown Link — **A**
- [x] `CTX-11` Copy Contents — **A**
- [x] `CTX-12` Open Folder With — **A**
- [x] `CTX-13` Make Symlink — **A**
- [x] `CTX-14` Cut & Paste — **A**
- [x] `CTX-15` Move To (destination picker + recents) — **A**
- [x] `CTX-16` Copy To (destination picker + recents) — **A**
- [x] `CTX-17` Copy Here / Move Here — **A**
- [x] `CTX-18` Share (old-style submenu) — **A**
- [x] `CTX-19` Inline share services — **A**
- [x] `CTX-20` Open in App — **A**
- [x] `CTX-21` Open in Terminal (multiple terminal apps) — **A**
- [x] `CTX-22` AirDrop — **A**
- [x] `CTX-23` Email — **A**
- [x] `CTX-24` Run Shortcut — **A**
- [x] `CTX-25` Update Modified Date — **A**
- [x] `CTX-26` Folder Color — **A**
- [x] `CTX-27` Toggle Hidden Files — **A**
- [x] `CTX-28` New Folder Inside — **A**
- [x] `CTX-29` Flatten Folder — **A**
- [x] `CTX-30` Make Executable — **A**
- [x] `CTX-31` Invert Selection — **A**
- [x] `CTX-32` Delete Immediately — **A**
- [x] `CTX-33` Copy Checksum (SHA-1/256/384/512, MD5, CRC32) — **A**
- [x] `CTX-34` Unquarantine — **A**
- [x] `CTX-35` Scan QR Code — **A**
- [x] `CTX-36` Print — **A**
- [x] `CTX-37` Remove Location Metadata — **A**
- [x] `CTX-38` Remove All Metadata — **A**
- [x] `CTX-39` Lock / Unlock — **A**
- [x] `CTX-40` Git: Go to Root — **A**
- [x] `CTX-41` Git: Show on GitHub — **A**
- [x] `CTX-42` App: Bundle Identifier — **A**
- [x] `CTX-43` App: Version — **A**
- [x] `CTX-44` App: Show on App Store — **A**
- [x] `CTX-45` App: Copy App Store URL — **A**
- [x] `CTX-46` Is Identical — **A**
- [x] `CTX-47` Is Identical (interactive) — **A**
- [x] `CTX-48` Copy Folder Tree — **A**
- [x] `CTX-49` Combine Contents of Folders — **A**
- [x] `CTX-50` Show Symlink Original — **A**

## macOS Services

System-wide Services menu entries. Most wrap the same action objects as the context menu items —
build the action layer once and expose it through both surfaces.

- [x] `SVC-01` Copy Path / Filename / File URL — **A**
- [x] `SVC-02` Copy Markdown Link — **A**
- [x] `SVC-03` Copy File Contents — **A**
- [x] `SVC-04` Copy Checksum — **A**
- [x] `SVC-05` AirDrop — **A**
- [x] `SVC-06` Run Shortcut — **A**
- [x] `SVC-07` Scan QR Code — **A**
- [x] `SVC-08` Email — **A**
- [x] `SVC-09` Open URLs / Copy URLs — **A**
- [x] `SVC-10` Move To / Copy To (Finder) — **A**
- [x] `SVC-11` Open in Terminal — **A**
- [x] `SVC-12` Update Modified Date — **A**
- [x] `SVC-13` Make Symlink — **A**
- [x] `SVC-14` Unquarantine — **A**
- [x] `SVC-15` New Folder Inside — **A**
- [x] `SVC-16` Flatten Folder — **A**
- [x] `SVC-17` Make Executable — **A**
- [x] `SVC-18` New Text File in Finder — **A**
- [x] `SVC-19` Invert Selection in Finder — **A**
- [x] `SVC-20` Toggle Hidden Files in Finder — **A**
- [x] `SVC-21` Lock / Unlock — **A**
- [x] `SVC-22` Are Files Identical (standard) — **A**
- [x] `SVC-23` Are Files Identical (interactive) — **A**
- [x] `SVC-24` Copy Folder Tree — **A**
- [x] `SVC-25` Combine Contents of Folders — **A**
- [x] `SVC-26` Show Symlink Original — **A**

## AirDrop

- [x] `AIR-01` Automatically select the AirDrop target — **B**
- [x] `AIR-02` Move files received via AirDrop to a chosen folder — **A**
- [ ] `AIR-03` Prevent a Finder window opening when receiving via AirDrop — **D** *(no preference in `com.apple.NetworkBrowser` or any documented domain controls this)*

## Screenshots

- [ ] `SHOT-01` Show markup tools by default in the screenshot preview — **D** *(spiked: `com.apple.screencapture` has no markup key, and the preview window exposes no Accessibility action for it)*
- [x] `SHOT-02` Auto-open the screenshot preview after capturing — **A**
- [x] `SHOT-03` Show or hide the mouse pointer in screenshots — **A**
- [x] `SHOT-04` Auto-copy screenshots to the clipboard — **A**
- [x] `SHOT-05` Archive old screenshots automatically — **A**

## Utilities

- [x] `UTIL-01` Keep the computer awake, with menu bar icon — **A**
- [x] `UTIL-02` Cleaning Mode — blacken screen and disable input — **C**
- [x] `UTIL-03` Cat Mode — disable input without blackening — **C**
- [x] `UTIL-04` Exit Cleaning/Cat Mode by pressing Command six times — **C**
- [x] `UTIL-05` Run shortcuts from the menu — **A**
- [x] `UTIL-06` Automatically clear the clipboard on a timer — **A**
- [x] `UTIL-07` Clear clipboard (menu action and shortcut) — **A**
- [x] `UTIL-08` Center the mouse pointer on the primary display when waking/unlocking — **A**
- [x] `UTIL-09` Hide the mouse pointer after inactivity — **A**
- [x] `UTIL-10` Archive old items in the Downloads folder — **A**
- [x] `UTIL-11` Lowercase file extensions in Downloads — **A**
- [x] `UTIL-12` Empty trash (menu action and shortcut) — **A**
- [x] `UTIL-13` Eject all disks — **A**
- [x] `UTIL-14` Show desktop — **C** *(no public API; requires synthesising the key event)*
- [x] `UTIL-15` Sleep displays (menu action and shortcut) — **A**
- [x] `UTIL-16` Switch to the next/previous Space without animation — **D**
- [x] `UTIL-17` Pick a color on screen and copy it (Hex, RGB, OKLCH) — **A**
- [x] `UTIL-18` Flush the DNS cache — **A** *(needs an administrator prompt; `dscacheutil` and `mDNSResponder` both require root)*
- [x] `UTIL-19` Reset privacy permissions for any app — **A**
- [x] `UTIL-20` Export/import (back up) settings for any app — **A**
- [x] `UTIL-21` Offer to install apps from mounted DMG files — **A**
- [x] `UTIL-22` Auto-open downloaded calendar (.ics) files — **A**
- [x] `UTIL-23` Change the default browser without prompts — **D**
- [x] `UTIL-24` Override the Maps app language — **A**
- [ ] `UTIL-25` Disable Universal Clipboard without disabling Handoff — **D** *(spiked: `com.apple.coreservices.useractivityd` holds only pasteboard blob paths, no toggle separating clipboard sync from Handoff)*
- [x] `UTIL-26` Access hidden iMac and MacBook accent colors — **D**
- [x] `UTIL-27` Toggle Terminal with a keyboard shortcut — **A**
- [x] `UTIL-28` Toggle Stage Manager from its menu bar item — **D**

## App-specific integrations

- [x] `APPX-01` Copy message link in Mail — **A**
- [x] `APPX-02` Copy note link in Notes — **A**
- [x] `APPX-03` Safari: Delete and ⇧Delete navigate back and forward — **C**
- [x] `APPX-04` Show the Passwords menu bar window via shortcut — **B** *(the item comes from a hidden login item inside Passwords.app, `com.apple.Passwords.MenuBarExtra`, and answers to the Accessibility press action)*
- [x] `APPX-05` Show the Weather menu bar window via shortcut — **B** *(same shape as `APPX-04`, from `com.apple.weather.menu`)*
- [ ] `APPX-06` Show the Now Playing menu bar window via shortcut — **B** *(shipped and reachable by the same press action, but not confirmed on this Mac: Control Centre only puts Now Playing in the menu bar while media is playing, and it did not appear even then, so the identifier `com.apple.menuextra.now-playing` is taken from Control Centre's binary rather than observed)*

## System toggles

- [x] `TOG-01` Toggle dark mode — **A**
- [x] `TOG-02` Toggle Night Shift — **D**
- [x] `TOG-03` Toggle True Tone — **D**
- [x] `TOG-04` Toggle low power mode — **D**
- [x] `TOG-05` Toggle grayscale mode — **D** *(the `com.apple.universalaccess` write does not apply live; needs the private UniversalAccess framework)*
- [x] `TOG-06` Toggle desktop icons visibility — **A**
- [x] `TOG-07` Toggle desktop widgets visibility — **A**
- [x] `TOG-08` Toggle hot corners — **A**
- [ ] `TOG-09` Toggle iOS notifications — **D** *(spiked: `com.apple.ncprefs` carries no iPhone or continuity key; the setting appears to live outside preferences entirely)*
- [x] `TOG-10` Toggle mute sound — **A**
- [x] `TOG-11` Toggle mute microphone — **A**

## Automation surface

- [ ] `AUTO-01` Expose actions as Shortcuts actions (App Intents) — **A** *(implemented; the metadata bundle declares all three intents, but registration with Shortcuts could not be confirmed from an ad-hoc signed build — needs the Developer ID certificate)*

---

## Core infrastructure

Not user-facing features, but nothing above ships without them. Detailed in [PLAN.md](PLAN.md).

- [ ] `CORE-01` Xcode project, targets, Developer ID signing, notarization *(project and pipeline done; signing unverified — needs a Developer ID certificate)*
- [x] `CORE-02` `Feature` protocol and central registry
- [x] `CORE-03` Settings store and schema versioning
- [x] `CORE-04` Permission coordinator (Accessibility, Input Monitoring, Screen Recording, Automation) *(checks, asks, deep-links to the right pane, and re-synchronises when MacForge comes back to the front)*
- [x] `CORE-05` Shared multiplexed `CGEventTap` service
- [x] `CORE-06` Accessibility (`AXUIElement`) wrapper layer
- [x] `CORE-07` Global hotkey engine
- [x] `CORE-08` Settings UI shell with search and tag filters (Highlights / All / Windows switchers)
- [x] `CORE-09` Menu bar item and menu action framework
- [x] `CORE-10` Launch at login *(`SMAppService`, in Settings ▸ General; the switch follows what macOS actually did rather than the click, since registering can end up awaiting approval)*
- [x] `CORE-11` Finder Sync extension target
- [x] `CORE-12` File action layer shared by context menu, Services, and Shortcuts
- [x] `CORE-13` Sparkle updates and feedback reporting *(wired end to end; the update key pair is yours to generate — see [RELEASING.md](RELEASING.md))*
- [x] `CORE-14` CI: build, lint, test, notarize
