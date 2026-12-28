---
title: Configuration
order: 3
chapter: "03"
group: "guide"
summary: Annotated config.toml reference, hotkey syntax, on-disk storage paths, and verified bsparkle auto-updates.
prev_path: /docs/shortcuts-and-search/
prev_title: Shortcuts & Search
next_path: /docs/extensions/
next_title: Extensions Overview
---

## File Location

Heme reads its configuration from:

```text
$XDG_CONFIG_HOME/heme/config.toml
```

If `XDG_CONFIG_HOME` is unset or empty, it falls back to `~/.config/heme/config.toml`.

Changes made through inline Settings (<kbd>⌘,</kbd>) use comment-preserving atomic TOML edits (`toml.edit` + `write_atomic`), so your comments, blank lines, and custom formatting stay intact. If a value fails to parse, Heme falls back field-by-field to its default.

## Reference `config.toml`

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

# Per-extension settings tables are forwarded to `initialize`
[extensions.typescript-github]
api_url = "https://api.github.com"
```

| Key | Default | Notes |
| --- | --- | --- |
| `hotkey` | `"opt+space"` | Global summon shortcut parsed by `HotkeyChord.parse` |
| `launch_at_login` | `false` | Synced with macOS `SMAppService` |
| `show_menu_bar_icon` | `true` | Shows or hides the Erythro-Dash menu bar glyph |
| `auto_check_updates` | `true` | Automatically checks `update.json` via `bsparkle` |
| `theme` | `"system"` | `"system"`, `"dark"`, or `"light"` |
| `max_results` | `8` | Integer clamped to `4..=15` |
| `extra_dirs` | `[]` | Additional directories scanned at depth `2` |
| `excluded_apps` | `[]` | Apps to omit from search results |
| `[extensions.<id>]` | `{}` | Arbitrary TOML table passed to the extension as `settings` |

> [!IMPORTANT]
> Never store API tokens or passwords in `config.toml` — dotfiles get committed and synced. See [Where tokens should go](/docs/extensions/#where-tokens-should-go).

## Hotkey Syntax

Hotkeys combine at least one modifier with one key, joined by `+` (case-insensitive). Bare unmodified keys, `Escape`, and `Return` are rejected.

- **Modifier aliases:**
  - Command: `cmd`, `command`, `super`
  - Option: `opt`, `option`, `alt`
  - Control: `ctrl`, `control`
  - Shift: `shift`
- **Valid keys:**
  - Letters `a`–`z` and digits `0`–`9`
  - `space`, `tab`, `f1`–`f12`
  - Punctuation: `minus`/`-`, `equal`/`=`, `comma`/`,`, `period`/`.`, `slash`/`/`, `semicolon`/`;`, `quote`/`'`, `grave`/`` ` ``, `lbracket`/`[`, `rbracket`/`]`, `backslash`/`\`

Canonical serialization always writes modifiers in the order `ctrl+opt+shift+cmd+<key>`.

## On-Disk Directories

| Path | Holds | Written by |
| --- | --- | --- |
| `$XDG_CONFIG_HOME/heme/config.toml` (or `~/.config/heme/config.toml`) | Launcher & extension settings | You & Heme |
| `$XDG_CONFIG_HOME/heme/extensions/<id>/` (or `~/.config/heme/extensions/<id>/`) | Extension manifests, code, and icons | You |
| `~/Library/Application Support/heme/frecency.json` | Launch counts & timestamps | Heme |
| `~/Library/Application Support/heme/extensions.json` | Enabled/disabled state per extension | Heme |
| `~/Library/Application Support/heme/extension-data/<id>/` | Persistent extension data (`data_dir`) | The extension |
| `~/Library/Caches/heme/extensions/<id>/` | Disposable extension cache (`cache_dir`) | The extension |
| `~/Library/Logs/heme/extensions/<id>.log` | Extension stderr and stray stdout | Heme |

## Auto-Updates (`bsparkle`)

Instead of embedding Sparkle 2 or XPC helper binaries, Heme ships with **bsparkle**, a pure-Blood HTTPS/TLS updater:

- Downloads `update.json` from GitHub Releases (`releases/latest/download/update.json`).
- Verifies the manifest with an **Ed25519 signature** against `BSparklePublicKey` in `Info.plist`.
- Verifies the archive using streaming **SHA-256** and macOS **`SecStaticCode` Team ID** checks.
- Installs with atomic **APFS swaps** and prompts for Touch ID or admin elevation only if needed.
- Exposes inline progress and install controls directly inside Settings (<kbd>⌘,</kbd>) and the menu bar.
