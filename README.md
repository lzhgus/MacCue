<p align="center">
  <img src=".github/assets/icon.png" alt="MacCue" width="112">
</p>
<h1 align="center">MacCue</h1>
<p align="center"><strong>Every Mac app deserves a command palette.</strong></p>
<p align="center">
  <a href="https://github.com/lzhgus/MacCue/releases/latest">Download</a> ·
  <a href="https://github.com/lzhgus/MacCue/releases">Releases</a> ·
  <a href="https://www.awesomemacapp.com/app/maccue">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#keyboard">Keyboard</a>
</p>
<p align="center">
  <img src=".github/assets/hero.gif" width="720" alt="MacCue 2.0 searching Finder for tab and opening Actions in dark and light modes">
</p>

Press **⇧⌘P** in Finder, type **tab**, then press **Return** to open a new tab. Press **⌘K** on a result to give it an alias, save it as a favorite or copy its menu path.

MacCue 2.0 brings the same workflow to Mac apps that expose their menus through Accessibility. Inspired by Paletro, it is a clean-room implementation in Swift, AppKit and SwiftUI. **Free forever under the MIT license.**

![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-blue)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

## Download

Download the latest signed and notarized build from GitHub Releases:

→ **[MacCue on GitHub Releases](https://github.com/lzhgus/MacCue/releases/latest)**

Download the `.dmg`, drag MacCue to your Applications folder, and launch it. A
palette icon appears in your menu bar; press the global hotkey in any app to
summon the palette and search that app's menu commands. A short welcome window
walks you through the Accessibility permission on first launch.

Updates are delivered automatically via [Sparkle](https://sparkle-project.org)
(appcast served from this repo's `gh-pages` branch).

> [!IMPORTANT]
> MacCue needs **Accessibility** to read and run menu commands. Enable MacCue in **System Settings → Privacy & Security → Accessibility**. On macOS 27.3 or later, you may see **System & App Protection Override**. [Review Apple’s permission guide](https://support.apple.com/en-us/149699) and grant access only to a build you trust. Check that **MacCue → Settings → General** shows **Granted**.

## Graphite & Vermilion

| Dark · Finder commands | Light · ⌘K Actions |
| --- | --- |
| ![Matched characters, menu paths and shortcuts](.github/assets/palette-commands.png) | ![Run, favorite, set an alias, copy the path or hide a command](.github/assets/palette-actions.png) |

## Features

- **A palette for every app** — One global hotkey opens a palette over the app you're using and lists its real menu bar commands, including nested submenus. The non-activating panel keeps the app’s menus live. MacCue scans menus asynchronously in batches and refreshes cached results in the background.
- **Fast, forgiving search** — Fuzzy matching on titles, menu paths, shortcuts, aliases and Pinyin, with the matched characters highlighted. Usage history and favorites lift the commands you actually use.
- **Favorites and Recent** — Before you type, the palette shows your favorites, recently used commands and everything with a keyboard shortcut.
- **Submenus** — Tab drills into a submenu with a breadcrumb; ⇧Tab or Esc goes back.
- **Actions panel (⌘K)** — From the footer button, a right-click or ⌘K:
  - Menu commands: Run, Add/Remove Favorite (⌘⇧F), Set Alias…, Copy Menu Path, Hide in *App*, Open MacCue Settings… (⌘,).
  - Custom commands: Run, Favorite, Edit, Duplicate, Delete.
- **Custom commands** — Multiline shell scripts (`zsh`), AppleScript, open files/apps/URLs, or run Shortcuts, globally or for one app. Scripts ask before running.
- **Built-in system commands (optional)** — Toggle Dark Mode, show hidden files, Lock Screen, Sleep Display, Empty Trash, and System Settings panes.
- **Per-app behavior** — Enabled, Disabled, or *Smart Routing*: when the front app already uses the hotkey in its own menus (e.g. ⇧⌘P in VS Code), the app keeps it.
- **Menu filter** — Hide noisy items or whole submenus per app, from Settings or right in the palette.
- **Native look** — The Graphite & Vermilion theme in light, dark and Increased Contrast, with Comfortable/Compact density. The palette follows Reduce Transparency and Reduce Motion.
- **Settings you can move** — Export and import all rules, custom commands and preferences as JSON (merge or replace).
- **Private by design** — Everything runs locally. Menu contents and usage history never leave your Mac. History recording can be turned off.
- **Launch at login and automatic updates** via `SMAppService` and [Sparkle](https://sparkle-project.org).

## Keyboard

| Key | Action |
| --- | --- |
| ↑ ↓ / ⌃N ⌃P | Move selection |
| Page Up / Page Down | Move by page |
| ↩ | Run (or enter a submenu) |
| ⇥ / ⇧⇥ | Enter / leave submenu |
| ⌘K | Actions for the selected command |
| ⌘⇧F | Toggle favorite |
| ⌘, | Open Settings |
| Esc / ⌘W | Close actions, leave submenu, then close the palette |
| The app's own shortcut (e.g. ⌘⇧N) | Run that menu command directly |

## Default Hotkey

The default global hotkey is **⇧⌘P** (Shift+Cmd+P). Change it in Settings → General, which also warns when the current app uses the same shortcut.

## Build from Source

Requires macOS 14.0+, Xcode 16+, and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
# Install XcodeGen if you don't have it
brew install xcodegen

# Clone and build
git clone https://github.com/lzhgus/MacCue.git
cd MacCue
xcodegen generate
xcodebuild -project MacCue.xcodeproj -scheme MacCue -configuration Debug build
```

Or open the generated `MacCue.xcodeproj` in Xcode and press Cmd+R.

## Architecture

MacCue is a single-target SwiftUI + AppKit app (`MacCue/`), generated by XcodeGen from `project.yml`:

- `AppCoordinator.swift` — lifecycle, status item, palette presentation, palette requests (favorite, alias, hide…), command execution, live appearance.
- `Controllers/`
  - `PaletteWindowController` — the non-activating floating panel. It owns the single keyboard route (a local key monitor → `PaletteKeyboardAction` → `PaletteViewModel.handle`) and top-anchored resizing.
  - `SettingsWindowController`, `OnboardingWindowController`.
- `ViewModels/`
  - `PaletteViewModel` — results, grouping, submenus, hover vs. keyboard selection, and the ⌘K actions/alias editor state machine.
  - `PalettePresentation` — actions, requests/effects, empty states, and the shared layout math used by both the view and the window.
  - `SettingsViewModel`, `OnboardingViewModel`.
- `Views/` — `PaletteView` + `PaletteCommandList`, `OnboardingView`, and `Settings/` (General, Appearance, Applications, Commands, Search & History, About).
- `Theme/MacCueTheme.swift` — dynamic color tokens, type scale, palette material and keycaps.
- `Services/`
  - Menus: `MenuScanner` (batched, time-boxed AX reads), `MenuCache` (stale-while-revalidate, LRU), `MenuCommandPerformer` (press → re-resolve → synthetic-shortcut fallback).
  - Search: `CommandIndex`, `CommandSearch`, `CommandExecutor`.
  - Stores: `RulesStore`, `CustomCommandStore`, `CommandHistoryStore`, `PaletteSettingsStore`, `SettingsBackupService`.
  - System: `HotKeyManager`, `HotKeyConflictDetector`, `LaunchAtLoginService`, `AccessibilityPermissionService`, `BuiltInSystemCommandProvider`, `PaletteRequestHandler`.
- `Models/` — `Command`, `CustomCommand`, rule types.

App icons are rendered from `MacCue/Resources/IconSources/*.svg` with `swift scripts/render-icons.swift`.

Run the tests with:

```bash
xcodegen generate
xcodebuild test -project MacCue.xcodeproj -scheme MacCue -destination 'platform=macOS'
```

### Dependencies (Swift Package Manager)

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) — global hotkey recorder
- [Sparkle](https://github.com/sparkle-project/Sparkle) — auto-update with EdDSA signing

## Releasing

Releases are built, signed with a Developer ID, notarized, and published by
GitHub Actions on tag push. See [RELEASING.md](RELEASING.md) for the full
process and the required repository secrets.

## Contributing

Pull requests are welcome. For anything beyond small fixes, please open an
issue first to discuss what you'd like to change.

## License

[MIT](LICENSE) — free for personal and commercial use.

---

More Mac apps by the author · [Capso](https://github.com/lzhgus/Capso) · [Daydreamer](https://github.com/lzhgus/Daydreamer) · [MacQuit](https://www.awesomemacapp.com/app/macquit)
