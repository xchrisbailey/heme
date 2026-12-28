<p align="center">
  <img src="packaging/icon-1024.png" width="128" height="128" alt="Heme" />
</p>

# Heme

A dead-fast, native-feeling macOS application launcher written in [Blood](https://blood-lang.org/) (`0.0.25`) using Blood's GPU-accelerated `pkg/ui` library.

- **Liquid Glass / Vibrancy overlay:** Non-activating borderless `FloatingPanel` that appears over any Space (including fullscreen apps) via `NSGlassEffectView` / `NSVisualEffectView`. Shows a compact search bar until you start typing, then expands results smoothly downward.
- **Sub-millisecond search:** Warm, zero-alloc-per-candidate fuzzy + frecency ranker (`~1 µs` median over 250 apps via `blood bench`) backed by `pkg/fuzzy`.
- **Calculator:** Type `20% of 50`, `sqrt(2) * 3` or `5 km to mi` in search and press Return to copy the answer. Converts length, mass, volume, area, time, speed, data and temperature, offline.
- **Clipboard history:** Off by default. Turn it on from the built-in `Clipboard History` command (keyword `clip`) to keep text, links, images and copied files locally in `~/Library/Application Support/heme/clipboard/` (not encrypted). Records newest first, dedupes by moving existing items to the top, pins items at the top, and skips password-manager private types without reading them. Return pastes into the previous app with Accessibility permission, or copies without it. See [docs/clipboard.md](docs/clipboard.md).
- **Native app icons:** Uses Blood's Metal icon atlas (`IconKind.File` + startup `IconKind.Prewarm` + `evict_icon` on updates) for `.icns` and Asset Catalog icons without hitching.
- **Live directory watching:** `FSEventStream` self-pipe watcher wakes the event loop on app installs, updates, and removals while keeping idle CPU near zero.
- **Auto-updates (`bsparkle`):** Pure-Blood HTTPS/TLS updater with inline Liquid Glass progress and install controls in Settings and the menu bar, verified with Ed25519 signatures (`update.json`), streaming SHA-256, and `SecStaticCode` Team ID checks, with atomic APFS swaps and automatic Touch ID/admin elevation when needed.
- **Accessory process:** Runs with `LSUIElement = true` (no Dock icon), an optional macOS menu bar icon (`Open Heme`, `Settings…`, `Check for Updates…`, `Quit Heme`), direct `NSWorkspace` / `NSRunningApplication` launching (no `/usr/bin/open` fork/exec), and `SMAppService` launch-at-login.
- **Themes:** Optional Blood Rush, Neon Ronin, Spirit Grove, and Pixel Dungeon themes alongside the default glass appearance. Pixel Dungeon uses the DotGothic16 pixel font under the SIL Open Font License.

## Extensions

An extension is a folder in `~/.config/heme/extensions/` with an `extension.toml` manifest and some code. It adds commands to search, and each command can show a list, a detail page or a form that Heme draws itself. Write one in Lua (built in, nothing to install), TypeScript (Bun, Node or Deno) or as any executable.

- **Get started:** [docs/extensions.md](docs/extensions.md) goes from an empty folder to a working command. The [protocol](docs/extensions/protocol.md) and the [Lua API](docs/extensions/lua.md) have their own pages.
- **Examples:** [bookmarks in Lua](examples/lua-bookmarks), [GitHub search in TypeScript](examples/typescript-github) and [unit conversion in Blood](examples/blood-units).
- **Trust:** an extension runs with your full access to files and apps. There is no sandbox, so a new one stays off until you turn it on in **Settings → Extensions**.
- **Cost:** each extension is a separate process that starts when you open one of its commands and stops after 5 idle minutes. A crash or hang shows an error and leaves Heme running.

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
blood bench        # search, list filter and Markdown latency benchmarks
scripts/test-extensions.sh  # end-to-end extension tests against a release build
blood run heme.theme_shots.main -- OUTDIR  # PNG of every theme and view
./scripts/render-theme-art.sh               # re-render packaging/themes from scripts/theme-art
```

The end-to-end tests also run the TypeScript example on Bun, Node 22.18+ and Deno, so all three must be on `PATH`.

## Build & Run `.app` Bundle

```sh
./scripts/build-app.sh
open ~/.cache/heme/dist/Heme.app
```

Override signing identity, bundle ID, version, or bundle output directory with environment variables:

```sh
VERSION=0.1.0 \
BUILD_VERSION=0.1.0 \
BUNDLE_ID=com.xchrisbailey.heme \
SIGN_IDENTITY="Developer ID Application: ..." \
BSPARKLE_PUBLIC_KEY="<base64-ed25519-public-key>" \
BSPARKLE_FEED_URL="https://github.com/xchrisbailey/heme/releases/latest/download/update.json" \
./scripts/build-app.sh
```

[scripts/build-app.sh](scripts/build-app.sh) compiles the release binary, assembles `Heme.app` in `~/.cache/heme/dist/Heme.app` (override with `APP_OUT_DIR`), and signs it cleanly as a single hardened-runtime bundle with no embedded third-party frameworks or XPC helpers.

## Release Packaging, Signing, Notarization & Update Manifest

Generate a `bsparkle` Ed25519 keypair once:

```sh
blood run heme.sign_update.main -- keygen
```

Package a release `.zip`, `.dmg`, `SHA256SUMS.txt`, and (optionally) `update.json`:

```sh
# Local Developer ID + notarization (keychain profile):
VERSION=0.1.0 \
SIGN_IDENTITY="Developer ID Application: ..." \
NOTARY_PROFILE="heme-notary" \
BSPARKLE_PUBLIC_KEY="<base64-ed25519-public-key>" \
BSPARKLE_PRIVATE_KEY="<base64-32-byte-ed25519-seed>" \
./scripts/package-release.sh
```

For CI, [scripts/package-release.sh](scripts/package-release.sh) also accepts:
- **App Store Connect API key (recommended for GitHub Actions):** `ASC_API_KEY_PATH`, `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID`
- **Apple ID + app-specific password:** `APPLE_ID`, `APPLE_APP_PASSWORD`, `APPLE_TEAM_ID`
- **Headless Ed25519 manifest signing:** `BSPARKLE_PRIVATE_KEY` (or `SPARKLE_ED_PRIVATE_KEY` / `BSPARKLE_KEY_FILE`)

Notarization submits and staples both `Heme.app` (inside the `.zip`) and the `.dmg`, and validates Gatekeeper via `spctl`. Standalone manifest generation is available at [scripts/generate-update-manifest.sh](scripts/generate-update-manifest.sh).

A ready-to-publish Homebrew Cask template lives at [packaging/Casks/heme.rb](packaging/Casks/heme.rb) (with `auto_updates true`).

## Automated GitHub Releases

Bump `version` in [package.blood](package.blood) and merge to `main`. [.github/workflows/ci.yml](.github/workflows/ci.yml) runs `blood check`, `blood test`, `blood lint`, and `bash -n scripts/*.sh` on `macos-15`. Once CI succeeds on `main` and no `v<version>` tag exists yet, [.github/workflows/release.yml](.github/workflows/release.yml) builds `Heme.app`, signs it with Developer ID, notarizes and staples both the app and `.dmg`, generates and verifies `update.json` via `bsparkle`, validates Gatekeeper and checksums, and publishes a full (non-prerelease) GitHub Release `v<version>` so `releases/latest/download/update.json` updates automatically.

PRs touching `.github/workflows/release.yml`, `scripts/**`, `packaging/**`, or `package.blood` run the full build/sign/notarize/manifest dry-run without publishing.

Required GitHub Actions secrets:

| Secret | Description |
| --- | --- |
| `CSC_LINK` | Base64-encoded Developer ID Application `.p12` certificate (team `5U2B7W5F39`) |
| `CSC_KEY_PASSWORD` | Export password for the `.p12` |
| `APPLE_API_KEY_P8` | Contents of the App Store Connect API `.p8` key |
| `APPLE_API_KEY_ID` | App Store Connect API key ID |
| `APPLE_API_ISSUER` | App Store Connect issuer UUID |
| `BSPARKLE_PRIVATE_KEY` (or `SPARKLE_ED_PRIVATE_KEY`) | Base64-encoded 32-byte Ed25519 private seed matching `BSPARKLE_PUBLIC_KEY` in [scripts/build-app.sh](scripts/build-app.sh) |

## Default Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `⌥ Space` | Summon / dismiss Heme (configurable) |
| `↓` / `Ctrl+N` / `Tab` | Next result |
| `↑` / `Ctrl+P` / `Shift+Tab` | Previous result |
| `↵` | Launch or focus selected app, open a command, copy a calculator answer, or run an item's first action |
| `⌘↵` | Reveal selected app in Finder; run an item's second action; submit a form |
| `⌘K` | Show the actions of the selected extension or clipboard item, or page |
| `⌘R` | Retry a failed extension request, or reload an extension that changed |
| `⌘1`–`⌘9` | Launch visible result #1–#9 immediately |
| `Esc` | Cancel recording → exit Settings → clear query → back one extension view → dismiss & restore focus |
| `⌘,` | Toggle inline Settings view |
| `⌘Q` | Quit Heme |

## Configuration

Stored at `$XDG_CONFIG_HOME/heme/config.toml` (or `~/.config/heme/config.toml`). Edits preserve comments and formatting:

```toml
# Heme configuration
hotkey = "opt+space"
launch_at_login = false
show_menu_bar_icon = true
auto_check_updates = true
theme = "system" # "system", "dark", "light", "blood-rush", "neon-ronin", "spirit-grove", "pixel-dungeon"
max_results = 8  # clamped to 4..=15
extra_dirs = []
excluded_apps = []
clipboard_history = false   # off until you turn it on
clipboard_max_items = 500   # unpinned items kept; 0 or less falls back to 500
clipboard_max_days = 30     # unpinned expiry in days; 0 or less falls back to 30
clipboard_ignored_apps = [] # bundle ids skipped when the app was in front for a copy
```

Frecency data is persisted at `~/Library/Application Support/heme/frecency.json`. Clipboard history is stored at `~/Library/Application Support/heme/clipboard/` (folder `0700`, files `0600`, not encrypted) only after you turn it on.

### Clipboard History permissions

- **Accessibility** (`Privacy & Security > Accessibility`) is needed for Return to **Paste** into the previous app. Without it, Return **Copies** instead and the action menu has **Open System Settings** for Accessibility. Heme only checks/requests permission in response to a user action, never at startup.
- On macOS 15.4+, if **Privacy & Security > Paste from Other Apps** is set to never allow Heme (`accessBehavior == alwaysDeny`), Heme does not read the pasteboard and the Clipboard History page links to that setting.
- Passwords/password managers that mark items with `org.nspasteboard.ConcealedType`, `org.nspasteboard.TransientType`, `org.nspasteboard.AutoGeneratedType` or `com.agilebits.onepassword` are skipped without reading their data. Copies while secure input is active because of another app are skipped too.

## Manual macOS Desktop Checklist

1. Launch `open ~/.cache/heme/dist/Heme.app` — confirm no Dock icon appears (`LSUIElement`), the menu bar icon appears (with **Open Heme**, **Settings…**, **Check for Updates…**, and **Quit Heme**), and idle CPU is ~0%.
2. Press `⌥ Space` on a normal Space and over a **fullscreen app** — confirm centered Liquid Glass overlay on the pointer's display with cursor focused and app icons rendered cleanly.
3. Type partial/acronym queries (`saf`, `term`, `find`, `vsc`) — confirm instant ranking, arrow-key navigation, and `↵` launching/focusing apps.
4. Press `Esc` — confirm focus returns cleanly to the previously active app.
5. Click outside the overlay — confirm it dismisses without stealing focus from the clicked window.
6. Press `⌘,` — test hotkey recording, `System`/`Dark`/`Light` theme switching, and Launch at Login (`SMAppService`), then restart `Heme.app` to confirm persistence.
7. Copy a dummy `.app` into `~/Applications` and delete it — confirm the index refreshes live within ~1 second.
8. Copy the three [examples](examples) into `~/.config/heme/extensions/` (build `blood-units` first) and turn them on in **Settings → Extensions**. Open each by name and by keyword, on a normal Space and over a fullscreen app.
9. Type quickly in **Search GitHub Repositories** — confirm no flicker and no stale rows.
10. Press `Esc` through nested extension views — confirm each step goes back one view and focus returns to the previous app.
11. With VoiceOver on, read an extension list, a detail page and a form.
12. Run an extension that calls `osascript` against another app — confirm macOS asks for permission on Heme's behalf. If it is refused without asking, add `NSAppleEventsUsageDescription` to `packaging/Info.plist.in`.
13. Focus a password field in an extension form, then click another app — confirm secure keyboard entry turns on and off again (`ioreg -l -w 0 | grep SecureInput`).
14. Update Heme through the built-in updater — confirm extensions still start.
15. Type `clip` or **Clipboard History** while it is off — confirm the off page explains what is stored, where, that it is not encrypted, that it stays on this Mac, and that private/password-manager items are skipped, and that nothing was recorded before. Turn it on and copy text, a link, an image and files in Finder — confirm each appears newest first with source app and age, previews cut cleanly, and search matches text beyond the preview.
16. Copy something already in the list and pin/unpin items — confirm dedupe moves it to the top, pinned items stay at the top, and items expire or trim according to `clipboard_max_days` / `clipboard_max_items` while pinned items remain. Confirm `~/Library/Application Support/heme/clipboard/` is `0700`, files are `0600`, and `tmutil isexcluded` reports excluded.
17. Copy a password from a password manager that marks it private — confirm nothing is added and pasteboard data is not read. With secure input active (`ioreg -l -w 0 | grep SecureInput`), copy normal text — confirm it is skipped.
18. With Accessibility off, press Return on a clipboard item — confirm it copies instead of pasting and ⌘K shows **Open System Settings**. Grant Accessibility, turn Clipboard History on, copy text, summon Heme and press Return on a text item while another app is in front — confirm the panel hides, that app becomes frontmost, and ⌘V pastes once. Confirm Heme's own Copy/Paste does not create duplicate entries.
19. Use ⌘K **Clear History** and **Turn Off** — confirm turning off stops recording and the off page says stored items are kept until cleared; clearing removes content files. If macOS 15.4+ **Paste from Other Apps** is set to never allow for Heme, confirm the page explains it and links to System Settings without attempting reads.
20. Trigger a corrupt or missing `index.json` in a scratch copy of the clipboard folder — confirm Heme does not crash, a corrupt index is moved aside, and content files are not silently deleted.
