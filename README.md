<p align="center">
  <img src="packaging/icon-1024.png" width="128" height="128" alt="Heme" />
</p>

# Heme

A dead-fast, native-feeling macOS application launcher written in [Blood](https://blood-lang.org/) (`0.0.25`) using Blood's GPU-accelerated `pkg/ui` library.

- **Liquid Glass / Vibrancy overlay:** Non-activating borderless `FloatingPanel` that appears over any Space (including fullscreen apps) via `NSGlassEffectView` / `NSVisualEffectView`. Shows a compact search bar until you start typing, then expands results smoothly downward.
- **Sub-millisecond search:** Warm, zero-alloc-per-candidate fuzzy + frecency ranker (`~1 µs` median over 250 apps via `blood bench`) backed by `pkg/fuzzy`.
- **Native app icons:** Uses Blood's Metal icon atlas (`IconKind.File` + startup `IconKind.Prewarm` + `evict_icon` on updates) for `.icns` and Asset Catalog icons without hitching.
- **Live directory watching:** `FSEventStream` self-pipe watcher wakes the event loop on app installs, updates, and removals while keeping idle CPU near zero.
- **Auto-updates (`bsparkle`):** Pure-Blood HTTPS/TLS updater with inline Liquid Glass progress and install controls in Settings and the menu bar, verified with Ed25519 signatures (`update.json`), streaming SHA-256, and `SecStaticCode` Team ID checks, with atomic APFS swaps and automatic Touch ID/admin elevation when needed.
- **Accessory process:** Runs with `LSUIElement = true` (no Dock icon), an optional macOS menu bar icon (`Open Heme`, `Settings…`, `Check for Updates…`, `Quit Heme`), direct `NSWorkspace` / `NSRunningApplication` launching (no `/usr/bin/open` fork/exec), and `SMAppService` launch-at-login.
- **Themes:** Optional Blood Rush, Neon Ronin, Spirit Grove, and Pixel Dungeon themes alongside the default glass appearance. Pixel Dungeon uses the DotGothic16 pixel font under the SIL Open Font License.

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
auto_check_updates = true
theme = "system" # "system", "dark", "light", "blood-rush", "neon-ronin", "spirit-grove", "pixel-dungeon"
max_results = 8  # clamped to 4..=15
extra_dirs = []
excluded_apps = []
```

`theme` selects the glass appearance with `"system"`, `"dark"`, or `"light"`, or a custom theme with `"blood-rush"`, `"neon-ronin"`, `"spirit-grove"`, or `"pixel-dungeon"`.

Frecency data is persisted at `~/Library/Application Support/heme/frecency.json`.

## Manual macOS Desktop Checklist

1. Launch `open ~/.cache/heme/dist/Heme.app` — confirm no Dock icon appears (`LSUIElement`), the menu bar icon appears (with **Open Heme**, **Settings…**, **Check for Updates…**, and **Quit Heme**), and idle CPU is ~0%.
2. Press `⌥ Space` on a normal Space and over a **fullscreen app** — confirm centered Liquid Glass overlay on the pointer's display with cursor focused and app icons rendered cleanly.
3. Type partial/acronym queries (`saf`, `term`, `find`, `vsc`) — confirm instant ranking, arrow-key navigation, and `↵` launching/focusing apps.
4. Press `Esc` — confirm focus returns cleanly to the previously active app.
5. Click outside the overlay — confirm it dismisses without stealing focus from the clicked window.
6. Press `⌘,` — test hotkey recording, `System`/`Dark`/`Light` theme switching, and Launch at Login (`SMAppService`), then restart `Heme.app` to confirm persistence.
7. Copy a dummy `.app` into `~/Applications` and delete it — confirm the index refreshes live within ~1 second.
