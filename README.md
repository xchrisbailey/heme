# Heme

A dead-fast, native-feeling macOS application launcher written in [Blood](https://blood-lang.org/) (`0.0.25`) using Blood's GPU-accelerated `pkg/ui` library.

- **Liquid Glass / Vibrancy overlay:** Non-activating borderless `FloatingPanel` that appears over any Space (including fullscreen apps) via `NSGlassEffectView` / `NSVisualEffectView`.
- **Sub-millisecond search:** Warm, zero-alloc-per-candidate fuzzy + frecency ranker (`~1 µs` median over 250 apps via `blood bench`) backed by `pkg/fuzzy`.
- **Native app icons:** Uses Blood's Metal icon atlas (`IconKind.File` + startup `IconKind.Prewarm` + `evict_icon` on updates) for `.icns` and Asset Catalog icons without hitching.
- **Live directory watching:** `FSEventStream` self-pipe watcher wakes the event loop on app installs, updates, and removals while keeping idle CPU near zero.
- **Accessory process:** Runs with `LSUIElement = true` (no Dock icon), an optional macOS menu bar icon (`Open Heme`, `Settings…`, `Quit Heme`), direct `NSWorkspace` / `NSRunningApplication` launching (no `/usr/bin/open` fork/exec), and `SMAppService` launch-at-login.

## Requirements

- macOS 15+ on Apple Silicon (`arm64`)
- Blood `0.0.25` (`~/.blood/bin/blood`)
- Xcode Command Line Tools

## Development

```sh
blood pkg lock     # verify & lock dependencies
blood check        # typecheck & ownership check
blood test         # unit, macOS bridge, and headless UI tests (incl. 0-alloc warm frame)
blood lint         # soundness, style, and dead-code lints
blood bench        # 250-app fuzzy+frecency latency benchmarks
```

## Build & Run `.app` Bundle

```sh
./scripts/build-app.sh
open dist/Heme.app
```

Override signing identity, bundle ID, or version with environment variables:

```sh
VERSION=0.1.0 BUNDLE_ID=com.xchrisbailey.heme SIGN_IDENTITY="Developer ID Application: ..." ./scripts/build-app.sh
```

## Release Packaging & Homebrew Cask

```sh
# Produces dist/Heme-<version>-arm64.zip, dist/Heme-<version>-arm64.dmg, and SHA-256 checksums.
# Set NOTARY_PROFILE to notarize and staple automatically.
./scripts/package-release.sh
```

A ready-to-publish Homebrew Cask template lives at [packaging/Casks/heme.rb](packaging/Casks/heme.rb).

## Default Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌥ Space` | Summon / dismiss Heme (configurable) |
| `↓` / `Ctrl+N` / `Tab` | Next result |
| `↑` / `Ctrl+P` / `Shift+Tab` | Previous result |
| `↵` | Launch or focus selected app |
| `⌘↵` | Reveal selected app in Finder |
| `⌘1`–`⌘9` | Launch visible result #1–#9 immediately |
| `Esc` | Cancel recording → exit Settings → clear query → dismiss & restore focus |
| `⌘,` | Toggle inline Settings view |
| `⌘Q` | Quit Heme |

## Configuration

Stored at `$XDG_CONFIG_HOME/heme/config.toml` (or `~/.config/heme/config.toml`). Edits preserve comments and formatting:

```toml
# Heme configuration
hotkey = "opt+space"
launch_at_login = false
show_menu_bar_icon = true
theme = "system" # "system", "dark", or "light"
max_results = 8  # clamped to 4..=15
extra_dirs = []
excluded_apps = []
```

Frecency data is persisted at `~/Library/Application Support/heme/frecency.json`.

## Manual macOS Desktop Checklist

1. Launch `open dist/Heme.app` — confirm no Dock icon appears (`LSUIElement`), the menu bar icon appears (with **Open Heme**, **Settings…**, and **Quit Heme**), and idle CPU is ~0%.
2. Press `⌥ Space` on a normal Space and over a **fullscreen app** — confirm centered Liquid Glass overlay on the pointer's display with cursor focused and app icons rendered cleanly.
3. Type partial/acronym queries (`saf`, `term`, `find`, `vsc`) — confirm instant ranking, arrow-key navigation, and `↵` launching/focusing apps.
4. Press `Esc` — confirm focus returns cleanly to the previously active app.
5. Click outside the overlay — confirm it dismisses without stealing focus from the clicked window.
6. Press `⌘,` — test hotkey recording, `System`/`Dark`/`Light` theme switching, and Launch at Login (`SMAppService`), then restart `Heme.app` to confirm persistence.
7. Copy a dummy `.app` into `~/Applications` and delete it — confirm the index refreshes live within ~1 second.
