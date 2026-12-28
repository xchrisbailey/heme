# Heme

A dead-fast, native-feeling macOS application launcher written in [Blood](https://blood-lang.org/) (`0.0.25`) using Blood's GPU-accelerated `pkg/ui` library.

- **Liquid Glass / Vibrancy overlay:** Non-activating borderless `FloatingPanel` that appears over any Space (including fullscreen apps) via `NSGlassEffectView` / `NSVisualEffectView`. Shows a compact search bar until you start typing, then expands results smoothly downward.
- **Sub-millisecond search:** Warm, zero-alloc-per-candidate fuzzy + frecency ranker (`~1 µs` median over 250 apps via `blood bench`) backed by `pkg/fuzzy`.
- **Native app icons:** Uses Blood's Metal icon atlas (`IconKind.File` + startup `IconKind.Prewarm` + `evict_icon` on updates) for `.icns` and Asset Catalog icons without hitching.
- **Live directory watching:** `FSEventStream` self-pipe watcher wakes the event loop on app installs, updates, and removals while keeping idle CPU near zero.
- **Auto-updates (Sparkle 2):** Optional automatic checks and manual **Check for Updates…** in both the menu bar and Settings, verified with EdDSA signatures via `appcast.xml` on GitHub Releases.
- **Accessory process:** Runs with `LSUIElement = true` (no Dock icon), an optional macOS menu bar icon (`Open Heme`, `Settings…`, `Check for Updates…`, `Quit Heme`), direct `NSWorkspace` / `NSRunningApplication` launching (no `/usr/bin/open` fork/exec), and `SMAppService` launch-at-login.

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
SPARKLE_PUBLIC_ED_KEY="<base64-ed25519-public-key>" \
SU_FEED_URL="https://github.com/xchrisbailey/heme/releases/latest/download/appcast.xml" \
./scripts/build-app.sh
```

By default `scripts/build-app.sh` downloads and SHA-256-verifies Sparkle `2.11.1` into `~/.cache/heme/sparkle-2.11.1` via [scripts/fetch-sparkle.sh](scripts/fetch-sparkle.sh), assembles `Heme.app` in `~/.cache/heme/dist/Heme.app` (override with `APP_OUT_DIR`), embeds `Sparkle.framework` with `ditto`, and signs nested XPC services/helpers inside-out (preserving `Downloader.xpc` entitlements, with `--timestamp` for non-ad-hoc identities). Keeping both outside the repository prevents `Sparkle.framework`'s symlinks from colliding with Blood's package loader during `blood check` / `blood test`. Set `INCLUDE_SPARKLE=0` to skip embedding Sparkle during quick local iterations.

## Release Packaging, Signing, Notarization & Appcast

Generate a Sparkle EdDSA keypair once (stored in your macOS Keychain):

```sh
./scripts/fetch-sparkle.sh
~/.cache/heme/sparkle-2.11.1/bin/generate_keys
# Export the 32-byte Ed25519 seed for SPARKLE_ED_PRIVATE_KEY in GitHub Actions:
~/.cache/heme/sparkle-2.11.1/bin/generate_keys -x sparkle_ed_key.txt
```

Package a release `.zip`, `.dmg`, `SHA256SUMS.txt`, and (optionally) `appcast.xml`:

```sh
# Local Developer ID + notarization (keychain profile):
VERSION=0.1.0 \
SIGN_IDENTITY="Developer ID Application: ..." \
NOTARY_PROFILE="heme-notary" \
SPARKLE_PUBLIC_ED_KEY="<base64-ed25519-public-key>" \
GENERATE_APPCAST=1 \
./scripts/package-release.sh
```

For CI, [scripts/package-release.sh](scripts/package-release.sh) also accepts:
- **App Store Connect API key (recommended for GitHub Actions):** `ASC_API_KEY_PATH`, `ASC_API_KEY_ID`, `ASC_API_ISSUER_ID`
- **Apple ID + app-specific password:** `APPLE_ID`, `APPLE_APP_PASSWORD`, `APPLE_TEAM_ID`
- **Headless Sparkle EdDSA signing:** `SPARKLE_ED_PRIVATE_KEY` (piped to `sign_update --ed-key-file -`) or `SPARKLE_ED_KEY_FILE`

Notarization submits and staples both `Heme.app` (inside the `.zip`) and the `.dmg`, and validates Gatekeeper via `spctl`. Standalone appcast generation is available at [scripts/generate-appcast.sh](scripts/generate-appcast.sh).

A ready-to-publish Homebrew Cask template lives at [packaging/Casks/heme.rb](packaging/Casks/heme.rb) (with `auto_updates true`).

## Automated GitHub Releases

Bump `version` in [package.blood](package.blood) and merge to `main`. [.github/workflows/ci.yml](.github/workflows/ci.yml) runs `blood check`, `blood test`, `blood lint`, and `bash -n scripts/*.sh` on `macos-15`. Once CI succeeds on `main` and no `v<version>` tag exists yet, [.github/workflows/release.yml](.github/workflows/release.yml) builds `Heme.app` with Sparkle `2.11.1`, signs inside-out with Developer ID, notarizes and staples both the app and `.dmg`, generates and validates `appcast.xml`, verifies Gatekeeper and checksums, and publishes a full (non-prerelease) GitHub Release `v<version>` so Sparkle's `releases/latest/download/appcast.xml` feed updates automatically.

PRs touching `.github/workflows/release.yml`, `scripts/**`, `packaging/**`, or `package.blood` run the full build/sign/notarize/appcast dry-run without publishing.

Required GitHub Actions secrets:

| Secret | Description |
| --- | --- |
| `CSC_LINK` | Base64-encoded Developer ID Application `.p12` certificate (team `5U2B7W5F39`) |
| `CSC_KEY_PASSWORD` | Export password for the `.p12` |
| `APPLE_API_KEY_P8` | Contents of the App Store Connect API `.p8` key |
| `APPLE_API_KEY_ID` | App Store Connect API key ID |
| `APPLE_API_ISSUER` | App Store Connect issuer UUID |
| `SPARKLE_ED_PRIVATE_KEY` | Base64-encoded 32-byte Sparkle EdDSA private seed (matching the public key baked into [scripts/build-app.sh](scripts/build-app.sh)) |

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
theme = "system" # "system", "dark", or "light"
max_results = 8  # clamped to 4..=15
extra_dirs = []
excluded_apps = []
```

Frecency data is persisted at `~/Library/Application Support/heme/frecency.json`.

## Manual macOS Desktop Checklist

1. Launch `open ~/.cache/heme/dist/Heme.app` — confirm no Dock icon appears (`LSUIElement`), the menu bar icon appears (with **Open Heme**, **Settings…**, **Check for Updates…**, and **Quit Heme**), and idle CPU is ~0%.
2. Press `⌥ Space` on a normal Space and over a **fullscreen app** — confirm centered Liquid Glass overlay on the pointer's display with cursor focused and app icons rendered cleanly.
3. Type partial/acronym queries (`saf`, `term`, `find`, `vsc`) — confirm instant ranking, arrow-key navigation, and `↵` launching/focusing apps.
4. Press `Esc` — confirm focus returns cleanly to the previously active app.
5. Click outside the overlay — confirm it dismisses without stealing focus from the clicked window.
6. Press `⌘,` — test hotkey recording, `System`/`Dark`/`Light` theme switching, and Launch at Login (`SMAppService`), then restart `Heme.app` to confirm persistence.
7. Copy a dummy `.app` into `~/Applications` and delete it — confirm the index refreshes live within ~1 second.
