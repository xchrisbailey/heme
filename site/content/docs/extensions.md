---
title: Extensions Overview
order: 6
chapter: "06"
group: "extensions"
summary: Build your first Lua extension in 60 seconds, learn the extension.toml manifest schema, choose a runtime, and handle secrets safely.
prev_path: /docs/built-in-extensions/
prev_title: Built-in Extensions
next_path: /docs/extension-views/
next_title: Views, Actions & Effects
---

An extension is a folder with an `extension.toml` manifest and some code. It adds commands directly to Heme's search. Heme draws lists, detail pages, and forms natively in Liquid Glass — your extension just returns data.

Each extension runs in its own child process, started lazily the first time one of its commands is used, and communicates over stdin/stdout with JSON-RPC 2.0:

```mermaid
flowchart LR
  U[User in Heme] --> H[Heme Host UI]
  H -->|JSON-RPC stdin| E[Extension Process]
  E -->|Views + Effects stdout| H
  E -.->|Diagnostics stderr| L[Extension Log]
```

> [!NOTE]
> Heme already ships with [nine extensions](/docs/built-in-extensions/), including GitHub, Google Chrome, and Homebrew. This chapter is about writing your own.

## First Lua Extension

Make a folder at `~/.config/heme/extensions/hello` (or `$XDG_CONFIG_HOME/heme/extensions/hello` if `XDG_CONFIG_HOME` is set).

Create `extension.toml`:

```toml title="extension.toml"
api = 1
id = "hello"
name = "Hello"
description = "A first extension"
icon = "bolt"
runtime = "lua"
entry = "main.lua"

[[commands]]
id = "hello"
title = "Say Hello"
```

Create `main.lua`:

```lua title="main.lua"
function open(command, query)
  return {
    view = {
      type = "list",
      placeholder = "Say hello",
      empty = "No items",
      items = {
        {
          id = "hello",
          title = "Hello from Lua",
          keywords = { "hello" },
          actions = { { id = "copy", title = "Copy greeting" } },
        },
      },
    },
  }
end

function action(command, action, item)
  return { effects = { { type = "copy", text = "Hello, " .. tostring(item) } } }
end
```

Turn the extension on in Settings (<kbd>⌘,</kbd>), then search for **Say Hello** and press <kbd>↵</kbd>. Typing after the command opens filters its items locally; press <kbd>↵</kbd> on an item to copy the greeting. To receive every change of the search text in a `query` function instead, set `filter = "extension"` on the command.

## Choosing a Runtime

| Runtime | Needs on the Mac | Trade-offs |
| --- | --- | --- |
| `lua` | Nothing extra; built-in Lua 5.1 host | Fastest setup with zero runtime install. `io`, `os`, `require`, and `coroutine` are removed; callbacks cap at 50M steps and 64 MiB memory. Great for small commands using `heme.*`. |
| `typescript` | Bun, Node 22.18+ (23.6+ on 23.x), or Deno on `PATH` | Copy `sdk/typescript/heme.ts` into the folder; runs unchanged on Bun, Node, and Deno with framing, cancellation, stderr redirection, and types. Async `fetch` and JSON are effortless. |
| `exec` | A binary compiled for this Mac (Blood, Rust, Go, shell, etc.) | Zero runtime dependency and instant startup. You implement JSON-RPC framing yourself and rebuild per platform/arch. Entry must be `chmod +x`. |

## Manifest (`extension.toml`)

`extension.toml` is TOML. Unknown keys are ignored so newer manifests still load in older versions of Heme, except in `[permissions]`.

| Key | Required | Default | Meaning |
| --- | --- | --- | --- |
| `api` | yes | — | Protocol version. Must be `1`; a higher value reports that a newer Heme is required. |
| `id` | yes | — | Lowercase letters, digits, and hyphens, 1–64 chars. Must match the folder name. |
| `name` | yes | — | Non-empty display name for the extension. |
| `description` | no | `""` | Short description shown in Settings. |
| `icon` | no | `puzzlepiece.extension` | SF Symbol name, one emoji, or relative file path ending in `.png`, `.jpg`, `.jpeg`, `.icns`, or `.svg` (no `..` or empty components). |
| `runtime` | yes | — | `lua`, `typescript`, or `exec`. |
| `entry` | yes | — | Relative path to a regular file inside the folder. For `exec`, must be executable (`chmod +x`). |
| `engine` | no | `auto` | TypeScript only: `auto`, `bun`, `node`, or `deno`. `auto` tries Bun → Node → Deno. Ignored for other runtimes. |
| `args` | no | none | `exec` only: list of string arguments passed to the entry binary. Ignored for other runtimes. |
| `build` | no | `""` | Hint text describing how to build an `exec` entry. Shown in errors only; Heme never executes it. |
| `[permissions]` | no | no limits | What the extension may use. See [Permissions](#permissions). |
| `[[commands]]` | yes | — | At least one command table. |

### `[[commands]]` Fields

| Key | Required | Default | Meaning |
| --- | --- | --- | --- |
| `id` | yes | — | Non-empty command id, unique within the extension. Sent as `command` in requests. |
| `title` | yes | — | Non-empty title shown in search. |
| `subtitle` | no | `""` | Secondary line in search. |
| `keyword` | no | `""` | Single word (no spaces), unique within the extension. Typing `keyword ` opens the command. |
| `icon` | no | extension `icon` | Same icon formats as the extension icon. |
| `view` | no | `list` | `list`, `detail`, `form`, or `none`. |
| `filter` | no | `heme` | `heme` filters list items locally; `extension` sends a `query` request on every edit. |

Heme scans direct child folders of the extensions directory. Folders starting with `.` are skipped, and symlinked folders are followed (great for keeping extension source in your own repo). Broken extensions are reported alongside working ones.

## Settings in `config.toml`

Add a table under `[extensions.<id>]` in `config.toml`:

```toml
[extensions.typescript-github]
api_url = "https://api.github.com"
```

Heme forwards that table as `settings` in `initialize` (an empty object `{}` when omitted). TOML strings, numbers, booleans, arrays, and tables map directly to JSON values. An extension you add yourself stays off until you turn it on in Settings.

## Permissions

Heme 0.3.5 and later hold an extension to the permissions it lists. Older versions ignore the list.

An extension with a `[permissions]` table can only use what the table lists. Put it above the first `[[commands]]`; an empty table allows nothing extra.

```toml
[permissions]
read = ["~/.ssh", "$setting:db_path"]    # files and folders it may read
write = ["~/notes"]                      # files and folders it may read and change
run = ["/usr/bin/sqlite3"]               # programs, by full path
http = ["api.example.com", "*.host.com"] # sites for heme.http, including redirects
env = ["GITHUB_TOKEN"]                   # environment variables
terminal = ["ssh"]                       # programs it may run in your terminal
launch = ["OpenCode", "obsidian:"]       # apps, $setting:<key>, and links other than web and mail
network = false                          # any network access, for programs and executables
calendar = true                          # your calendar events, to read only (Lua only)
```

- **Without the table, nothing is limited.** The extension runs as you, with your full access to files, the network, environment variables and the Keychain. Only turn on code you trust.
- **`full_access = "<why>"`** turns every limit off and records the reason. Controlling other apps with AppleScript needs it.
- **Always allowed:** reading its own folder, using its data and cache folders, `HOME`, and opening web and mail links.
- **Never allowed:** changing Heme's own folders, whatever `write` says.
- **Paths** start with `/`, `~/`, `$setting:<key>` (one of the extension's settings, text or a list) or `$env:<NAME>`. Links are followed first, so a link inside an allowed folder does not open up what it points to. To allow a file that people often link from elsewhere, such as `~/.ssh/config`, list the file itself.
- **Too broad:** your whole home folder only counts when it comes from a setting, which you control. A folder listed in `run` allows nothing.
- **`$env:` in a path** does not pass that variable on. List it in `env` too if the extension reads it.
- **`calendar`** needs Heme 0.3.8. macOS asks the person once, for Heme as a whole. After that, Heme decides which limited extensions see events.
- **An unknown key is an error**, unlike elsewhere in the manifest.

From Heme 0.3.6, the Extension Store shows this list before you install, and asks again before it gives an extension full access or an update asks for more. If the download asks for something else, Heme refuses it.

Lua functions check these rules themselves. Programs a Lua extension runs, and extensions written in TypeScript or as an executable, run under macOS's `sandbox-exec`, and so does anything they start. If it is missing, they do not run. Inside it:

- `http` does not apply, because macOS cannot limit access by site. Use `network = true`.
- Most environment variables are removed. `TMPDIR` points to the extension's cache folder, but `mktemp` ignores it; pass it a path.
- The clipboard, the Keychain, notifications, the calendar, other apps and `open` are out of reach. Use effects instead.

Two permissions deserve care. A program in `terminal` runs outside the sandbox with arguments the extension picks, and `ssh` can be told to run other programs. An app in `launch` runs normally too.

A crashing extension only stops its own process, and its log still shows what happened.

## Where Tokens Should Go

Do not put tokens in `config.toml` — people sync and commit dotfiles. Instead use:

- An environment variable (e.g. `GITHUB_TOKEN` or `GH_TOKEN`)
- An already-authenticated CLI helper (e.g. `gh auth token`)
- The macOS Keychain (e.g. `security find-generic-password`)

Never log tokens to stderr, and only attach bearer headers over `https://`.

## Compiled Extensions

Build compiled extensions on the Mac that will run them. macOS blocks unsigned downloaded executables, and wrong-architecture binaries will not start. Keep the source locally, build it, and run `chmod +x` on the entry path. Heme's `build` manifest field is displayed only as a hint and is never run automatically.
