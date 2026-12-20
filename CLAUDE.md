# Isle — guide for Claude Code

Isle is a macOS 14+ menu-bar app (no Dock icon) that turns the notch into an expandable "island".
Swift Package, SwiftUI views hosted in an AppKit `NSPanel`. No Xcode project, no third-party dependencies, no tests yet.

## Commands

| Task | Command |
|---|---|
| Compile check (fast, do this after every change) | `swift build` |
| Build the app bundle into `build/Isle.app` | `./build.sh` |
| Build, install to /Applications and relaunch | `./build.sh install` |
| List temperature sensors | `swift tools/sensors.swift` |

A change is not done until `swift build` passes with **zero new warnings**.
You cannot see the notch. After UI or behaviour changes, run `./build.sh install` and give me a short manual test checklist (what to hover/click, what I should see).

## Architecture (Sources/Isle)

- `main.swift` → `AppDelegate` (menu bar item, Nepali date, hotkeys, settings window) → `IslandController`.
- `IslandController.swift` — the panel, notch geometry (`IslandMetrics`), hover/expand logic, `IslandState` (shared UI state, current `IslandTab`).
- `IslandView.swift` — `NotchShape`, collapsed content, `ExpandedContent` (tab switch + drop handling), `Header`, Home tab, music panel.
- `Features.swift` — `Features`: the single container that creates every model once. Calendar, clipboard, shelf, notes, keep-awake, camera models live here too.
- `FeaturePanels.swift` — the SwiftUI panels for most tabs, plus shared bits (`PillButton`, `EmptyMessage`).
- `Activities.swift` / `ActivityViews.swift` — timer, downloads, meeting and keep-awake circles beside the notch; banners.
- `Settings.swift` — `Settings.shared` (persisted with `UserDefaults` in `didSet`) and the settings window tabs.
- Media: `NowPlaying.swift`, `MediaRemoteBridge.swift` (private MediaRemote framework), `Lyrics.swift` (LRCLIB + `LRC` parser).
- System: `SystemStats.swift` (CPU/GPU/temps via private HID sensors), `HeatTint.swift`, `BatteryMonitor.swift`.
- Files: `DropZones.swift`, `Converter.swift`, `Compressor.swift`, `CompressPicker.swift`.
- Glows: `EdgeEffects.swift` (short signals drawn around the notch), `Volume.swift`, `Reminders.swift` (eye rest, hour chime, night hours).
- Other: `Pomodoro.swift`, `Quotes.swift`, `NepaliDate.swift`, `GlobalHotkeys.swift`.

### Adding a feature: the usual wiring
1. Model: `final class XModel: ObservableObject` in its own file (or `Features.swift` if tiny).
2. Register it in `Features` (constructor injection if it depends on another model).
3. View: a `struct XPanel: View` taking the model.
4. If it is a new tab: add a case to `IslandTab` (title + SF Symbol) and to the `switch` in `ExpandedContent.tabContent`.
5. If it needs a setting: add a `@Published` property with a `UserDefaults` `didSet` and its default in `Settings.init`, then a control in the right settings tab. New optional features default to **off**.
6. New permission (camera, calendar, automation…): add the usage string to `Resources/Info.plist` and the README permissions table.

## Rules

- Match the existing style: small `final class` models, plain SwiftUI, `// MARK:` sections, short doc comments explaining *why*.
- No new dependencies or Swift packages without asking me first.
- Private APIs (MediaRemote, HID thermal sensors) must fail silently: hide the info, never crash.
- Nothing leaves the Mac unless the README says so. Any new network call → ask first, then document it under "Things to know".
- Don't refactor code unrelated to the task. If you spot something worth fixing, list it at the end instead.
- Keep `README.md` in sync when a user-visible feature is added, changed or removed.
- Never touch `build/`, `.build/`, `LICENSE`, or the release zip.

## Git

- Commits must be authored by me (the repo's git config). **Never** add `Co-Authored-By` or "Generated with Claude Code" lines.
- Message style (see `git log`): one imperative, sentence-case line describing the user-visible effect, no prefix, no period.
  e.g. `Add a Pomodoro timer to the Timer tab`, `Seek from the progress bar and keep showing the music player`.
- One feature or fix per commit. Bigger features go on a branch named after the feature (`pomodoro`), merged into `main` when done.
- Don't push, merge or force-push unless I ask.

## Workflow

Use the slash commands in `.claude/commands/`:
- `/feature <idea>` — plan → approve → build → verify → commit.
- `/fix <bug>` — reproduce/locate → minimal fix → verify.
- `/ship` — final check, README, commit, push.
- `/review` — critique uncommitted changes before committing.

For anything touching more than 2 files, show a short plan and wait for my OK before editing.
