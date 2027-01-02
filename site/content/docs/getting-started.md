---
title: Getting Started
order: 1
chapter: "01"
group: "guide"
summary: Install the signed macOS bundle, build from source with Blood, and launch Heme for the first time.
next_path: /docs/shortcuts-and-search/
next_title: Shortcuts & Search
---

## Requirements

- **macOS 15+ (Sequoia)** on **Apple Silicon (`arm64`)**
- Building from source additionally requires **Blood `0.0.30`** (`~/.blood/bin/blood`) and Xcode Command Line Tools

## Install a Prebuilt Release

Download the latest signed and notarized disk image from [GitHub Releases](https://github.com/xchrisbailey/heme/releases/latest):

1. Open the downloaded `Heme-<version>-arm64.dmg`.
2. Drag **Heme.app** into `/Applications`.
3. Launch Heme and press <kbd>⌥ Space</kbd>.

Releases are signed with Developer ID, notarized and stapled by Apple, and auto-update via Heme's built-in pure-Blood `bsparkle` updater.

> [!TIP]
> A ready-to-publish Homebrew Cask template lives in the repository at `packaging/Casks/heme.rb` with `auto_updates true`.

## Build from Source

Clone the repository and run the development checks or assemble a local `.app` bundle:

```sh
git clone https://github.com/xchrisbailey/heme
cd heme

blood pkg lock     # verify & lock dependencies
blood check        # typecheck & ownership check
blood test         # unit, macOS bridge, and headless UI tests
blood lint         # soundness, style, and dead-code lints
blood bench        # 250-app fuzzy + frecency latency benchmarks
```

Build and launch the bundle:

```sh
./scripts/build-app.sh
open ~/.cache/heme/dist/Heme.app
```

[scripts/build-app.sh](https://github.com/xchrisbailey/heme/blob/main/scripts/build-app.sh) compiles the release binary, assembles `Heme.app` in `~/.cache/heme/dist/Heme.app` (override with `APP_OUT_DIR`), and signs it cleanly as a single hardened-runtime bundle with no embedded third-party frameworks or XPC helpers.

You can override signing or update settings via environment variables:

```sh
VERSION=0.3.10 \
BUILD_VERSION=0.3.10 \
BUNDLE_ID=com.xchrisbailey.heme \
SIGN_IDENTITY="Developer ID Application: ..." \
BSPARKLE_PUBLIC_KEY="<base64-ed25519-public-key>" \
BSPARKLE_FEED_URL="https://github.com/xchrisbailey/heme/releases/latest/download/update.json" \
./scripts/build-app.sh
```

## First Launch

Heme runs as a macOS accessory process (`LSUIElement = true`), so it intentionally stays out of your Dock and App Switcher:

- Look for the tiny **Erythro-Dash** glyph in your menu bar with **Open Heme**, **Settings…**, **Check for Updates…**, and **Quit Heme**.
- Press <kbd>⌥ Space</kbd> from any Space — including fullscreen apps — to summon the Liquid Glass overlay on the display where your pointer lives.
- Press <kbd>⌘,</kbd> while Heme is open to toggle inline Settings, where you can rebind the hotkey, pick a theme, enable **Launch at Login** (`SMAppService`), or turn on [built-in extensions](/docs/built-in-extensions/).
- Type `clip` to set up [Clipboard History](/docs/clipboard-history/), which is off until you turn it on.

> [!NOTE]
> Pressing <kbd>Esc</kbd> or clicking outside the overlay dismisses Heme cleanly without stealing focus from the previously active app.
