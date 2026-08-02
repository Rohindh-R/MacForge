# MacForge — Implementation Plan

MacForge is a single macOS app that fixes day-to-day macOS friction — the accumulated
small frustrations that each have a workaround nobody remembers, gathered into one place
and made switchable.

The complete feature inventory lives in [FEATURES.md](FEATURES.md) — **210 features**. This
document covers how we build them and in what order.

## Ground rules

Every line of this app is written from scratch. No source, assets, icon, interface text, or
marketing copy is taken from any other application: what a feature *does* is a behaviour of
macOS, but how it is described and drawn is ours to write. Where an existing app solves the
same problem, study the behaviour macOS exposes, never the other app's implementation.
MIT-licensed libraries are fair to depend on — that is what they are published for.

---

## Architecture decisions

### 1. Not sandboxed. Not the App Store.

Event taps, Accessibility control of other apps, `defaults` writes to other domains, and
restarting the Dock are all incompatible with the App Store sandbox. This is not a close
call — the sandbox exists precisely to prevent an app reaching outside itself, which is
what almost every feature here does.

**Decision:** non-sandboxed app, Developer ID signed, notarized, distributed as a DMG with Sparkle
for updates. This is settled by the platform, not a preference — accepting the sandbox would delete
roughly two-thirds of the feature list.

The one exception is the Finder Sync extension, which macOS *forces* to be sandboxed even inside a
non-sandboxed host. It therefore cannot call into the host directly and needs an app group plus
XPC to reach shared state. Budget for that in `CORE-11`; it is the single most awkward boundary in
the project.

### 2. Every feature is an object in a registry.

210 features cannot each be a hand-wired toggle with bespoke settings UI. Each feature conforms to
one protocol and registers itself:

```swift
protocol Feature {
  static var id: FeatureID { get }
  static var metadata: FeatureMetadata { get }   // title, blurb, category, tags, permissions
  func activate() throws
  func deactivate()
}
```

`FeatureManager` observes each feature's toggle and calls `activate`/`deactivate`. Everything else
falls out of this:

- The settings UI is **generated** from registry metadata, so a new feature needs zero UI code.
- *Highlights*, *All*, and *For Windows switchers* are tag filters over
  `metadata.tags` — not three separate screens.
- The permission coordinator reads `metadata.permissions` and can block activation with an inline
  "needs Accessibility" prompt instead of each feature checking by hand.

Getting this protocol right in Phase 0 is worth more than any individual feature. Getting it wrong
means 200 refactors.

### 3. One event tap, multiplexed.

Roughly 40 features need to observe or swallow key and mouse events. One `CGEventTap` per feature
would mean 40 taps in the input path — measurable latency, and a single misbehaving tap can get the
whole app disabled by the system.

**Decision:** a single `EventTapService` owning one tap, dispatching to registered handlers by
event type, installed lazily only while at least one consumer is enabled, and re-armed
automatically when macOS disables it on timeout. This is what lets us claim features are
event-driven and only active when needed.

### 4. File actions are written once and exposed three ways.

`CTX-*` (50 items), `SVC-*` (26 items), and much of `AUTO-01` are the same operations behind
different surfaces: Finder context menu, Services menu, Shortcuts. Writing them three times is 3×
the bugs.

**Decision:** a `FileAction` protocol in a shared framework target. The Finder Sync extension, the
`NSServices` provider, and the App Intents all enumerate the same registry. This turns the largest
block in the feature list — 76 items, 36% of the total — into one implementation plus three thin
adapters.

### 5. Tier D features get a timeboxed spike before they get scheduled.

Every feature marked **D** or **E** in FEATURES.md depends on private or undocumented behavior.
Each gets a timeboxed spike that answers "is there a stable approach?" before it enters a phase. A
spike that fails is a real result: the feature moves to a *Blocked* list with its findings recorded,
rather than silently rotting in a backlog.

---

## Stack

| Concern | Choice |
|---------|--------|
| Language | Swift 6, strict concurrency |
| UI | SwiftUI, AppKit where SwiftUI cannot reach |
| Minimum OS | macOS 26 |
| Project generation | XcodeGen (`project.yml` is the source of truth; the `.xcodeproj` is not committed) |
| Settings | `@Observable` store over `UserDefaults` — no dependency |
| Login item | `SMAppService` directly — no dependency |
| Hotkeys | `KeyboardShortcuts` (MIT) — Phase 1 |
| Updates | Sparkle — Phase 7 (`CORE-13`) |
| Shortcuts | App Intents — Phase 2 |
| Lint | SwiftLint + SwiftFormat, warnings as errors |

**MacForge currently has zero external dependencies.** Two that were originally planned were
dropped on contact:

- `LaunchAtLogin-Modern` wraps three lines of `SMAppService`.
- `Defaults` exists to give statically-typed keys, which does not apply here — 210 features need
  keys built dynamically from ``FeatureID``. An `@Observable` store is smaller and integrates
  better with SwiftUI.

`KeyboardShortcuts` and `Sparkle` still earn their place; add them in the phase that needs them.
Look up the current stable version when adding a dependency and pin exactly — do not carry
versions over from this document.

### Targets

```
MacForge.app                (non-sandboxed host)          ← exists
├── MacForgeKit.framework   (features, registry, services) ← exists
├── MacForgeActions         (FileAction registry)          ← Phase 2
├── FinderSync.appex        (sandboxed; context menu)      ← Phase 2
└── Shortcuts               (App Intents)                  ← Phase 2
```

Targets are added in the phase that needs them, not up front.

### Release and website tooling

Releasing is a command-line operation: `make release VERSION=x.y.z` runs preflight, checks,
version bump, build, notarize, package, tag, push, and GitHub release. The same scripts run in
CI on a `v*` tag. See [RELEASING.md](RELEASING.md).

The website in `website/` deploys to GitHub Pages. Its feature list is generated from
[FEATURES.md](FEATURES.md) by `Scripts/gen-site.sh`, so ticking a checkbox is what publishes a
feature as available. `website/features.json` is generated and gitignored — the site cannot
claim a feature the checklist does not.

> **Note for going public:** this file and [FEATURES.md](FEATURES.md) are internal engineering
> records and name the app whose feature set was surveyed. Nothing in the shipped surfaces —
> README, website, app, release notes — references it. Decide whether these two files should stay
> private before making the repository public.

---

## Phases

Each phase ends in a shippable app. No phase is a prerequisite for *understanding* the next, but
Phase 0 is a hard prerequisite for all of them.

The phases partition the feature list exactly by tier, which is what makes the risk profile
legible:

| Phase | Features | Tier |
|-------|---------:|------|
| 1, 2, 5 | 53 + 77 + 4 = **134** | all Tier A |
| 3 | **11** | all Tier B |
| 4 | **25** | all Tier C |
| 6, 7 | 9 + 31 = **40** | Tier D and E |
| | **210** | |

All the private-API risk is quarantined in the last two phases, which are also the last 19% of the
features. Stopping after Phase 5 yields a 170-feature app that depends on nothing undocumented.

These counts are the **initial estimate**. Tiers get confirmed by probing the real system, and
some move — three Phase 1 features have already been re-tiered from A after a spike showed the
public approach does not work. [FEATURES.md](FEATURES.md) carries the current tier and the reason
for each correction; it is the authority, not this table.

### Phase 0 — Foundation

`CORE-01` `CORE-02` `CORE-03` `CORE-09` `CORE-10`

Xcode project, targets, signing, notarization. The `Feature` protocol and registry. Settings store
with schema versioning. Menu bar item. Launch at login.

**Exit criteria:** app launches, signs, notarizes; settings window lists features generated from
the registry; exactly one trivial feature (`TOG-01`, dark mode) works end to end through the
registry. Ship it to yourself and run it for a day.

### Phase 1 — Tier A breadth

`CORE-07` `CORE-08` `CORE-04` · `TOG-01`, `TOG-05`–`TOG-08`, `TOG-10`, `TOG-11` · `UTIL-*` except
`UTIL-02/03/04/16/17/23/25/26/28` · `APP-01/02/06/08/09` · `SHOT-02`–`SHOT-05` ·
`MEDIA-04/06/07/08/11` · `KEY-01/07/11` · `DOCK-09/11/13` · `FIND-11/12/15` · `AIR-02/03` ·
`APPX-01/02`

The hotkey engine and settings search land here because everything after depends on them. Then the
whole Tier A surface — `defaults` domains, `NSWorkspace`, CoreAudio, `IOKit` HID remaps. Low risk,
high count.

**Exit criteria:** 53 features shipped. The app is already worth using daily.

### Phase 2 — File actions

`CORE-11` `CORE-12` · all `CTX-*` · all `SVC-*` · `AUTO-01`

The shared `FileAction` layer, then the Finder Sync extension, the Services provider, and the
Shortcuts actions on top of it. The app-group/XPC boundary is the risk here; do it first and prove
it with one action before writing the other 75.

**Exit criteria:** 77 more features. Running total 130 of 210 — **62% of the feature list, none of
it dependent on private API.**

### Phase 3 — Accessibility layer

`CORE-06` · `WIN-01`–`WIN-06` · `DOCK-05/06/07` · `FIND-10` · `AIR-01`

`AXUIElement` wrappers, then window management. Expect per-app quirks: Electron apps and anything
using a custom window server path will misbehave and need special-casing.

**Exit criteria:** ~11 features. Window management works across the top 20 apps you actually use.

### Phase 4 — Event tap layer

`CORE-05` · `FIND-01`–`FIND-08`, `FIND-13` · `APP-03/04/05/10` · `APPX-03` · `MEDIA-01/02/05` ·
`KEY-04/05/06/10` · `WIN-07` · `UTIL-02/03/04`

The shared tap, then the Finder key remaps that are the heart of the Windows-switcher story.

Known limitation to design around: these break against apps that
block keyboard input reading. Surface that in the UI rather than failing silently.

**Exit criteria:** ~25 features. Finder cut & paste works.

### Phase 5 — Screen capture

`OCR-01`–`OCR-03` · `UTIL-17` · `CTX-35` wiring

ScreenCaptureKit for capture, Vision for OCR and barcodes, the Translation framework for
`OCR-02`, and OKLCH conversion for the color picker.

**Exit criteria:** 4 features, self-contained, low risk.

### Phase 6 — Dock internals *(spike first)*

`DOCK-01`–`DOCK-04`, `DOCK-08`, `DOCK-10`, `DOCK-12` · `FIND-14/16`

Intercepting Dock icon clicks is the hardest thing in the project that is still clearly possible.
Spike it before scheduling: confirm an approach that survives a Dock restart and a macOS point
update.

**Exit criteria:** either the features ship, or the spike is written up and they move to Blocked.

### Phase 7 — Remaining Tier D/E

`NOTIF-*` · `MC-*` · `KEY-02/03/08/09` · `MEDIA-03/09/10` · `TOG-02/03/04/09` ·
`UTIL-16/23/25/26/28` · `APPX-04/05/06` · `SHOT-01` · `FIND-09/17` · `WIN-08` · `APP-07`

Each behind its own spike. Mission Control (`MC-*`) and the system menu bar windows
(`APPX-04`–`06`) are the least likely to be achievable — treat them as research, not commitments.

---

## Testing

Be honest about what is testable:

- **Unit tested:** the `FileAction` layer, checksums, path and metadata handling, OKLCH conversion,
  settings migration, feature registry wiring. This is most of Phase 2 and worth real coverage.
- **Integration tested:** event tap dispatch and hotkey routing, driven by synthetic `CGEvent`s.
- **Manual only:** anything touching the Dock, Mission Control, or another app's UI. Keep a written
  smoke checklist per phase and run it before each release; automation here costs more than it
  returns.

Every Tier D feature gets a regression note recording the macOS version it was verified on, so a
point-release break can be traced.

---

## Risks

| Risk | Impact | Response |
|------|--------|----------|
| macOS point release breaks Tier D features | High — visible breakage | Isolate private-API use behind protocols; feature-flag each so one break disables one feature, not the app |
| Finder Sync sandbox/XPC boundary proves awkward | Blocks Phase 2 (36% of features) | Prove the boundary with one action before building the other 75 |
| Accessibility permission handling frustrates users | Adoption | Permission coordinator with inline, per-feature prompts — never a modal wall at launch |
| Scope: 210 features is a very large project | Burnout | Phases 0–2 deliver 62% of features at low risk. Treat Phases 6–7 as optional |
| Notarization/signing friction | Ships nothing | Solve in Phase 0, in CI, before any feature work |

---

## Progress

Tick items in [FEATURES.md](FEATURES.md) as they ship. One feature per branch, one phase per
milestone.
