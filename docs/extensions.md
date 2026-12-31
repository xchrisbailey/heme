# Heme extensions

An extension is a folder with an `extension.toml` manifest and some code. It adds commands to Heme's search. Heme draws lists, detail pages and forms itself; the extension returns data. Each extension runs in its own child process, started the first time one of its commands is used, and talks to Heme with JSON-RPC 2.0 over stdin and stdout; the protocol is in [protocol.md](extensions/protocol.md). Lua extensions use the built-in Lua host described in [lua.md](extensions/lua.md).

## Built-in extensions

These ship inside Heme and are off until you turn them on in **Settings → Extensions**, where they are marked **Built in**. They follow the same rules as any other extension: a separate process, started on first use.

| Extension | Commands (keyword) | Needs |
|---|---|---|
| Kill Process | Kill Process (`kill`), Open Ports (`ports`) | — |
| Google Chrome | Search Chrome Tabs (`tabs`), History (`history`), Bookmarks (`bookmarks`), New Incognito Window | Tabs: permission to control Chrome, which macOS asks for once. History and bookmarks: Full Disk Access for Heme. |
| Homebrew | Search Homebrew (`brew`), Installed Homebrew Packages, Homebrew Upgrades | Homebrew |
| Visual Studio Code | Open Recent in VS Code (`code`), in Cursor (`cursor`) | VS Code or Cursor |
| GitHub | My Pull Requests (`prs`), Review Requests (`reviews`), My GitHub Issues (`issues`), GitHub Notifications, Search GitHub Repositories (`gh`) | The [GitHub CLI](https://cli.github.com), signed in with `gh auth login` |
| Apple Music | Apple Music (`music`), Play or Pause Music, Next Track, Previous Track, Favorite Current Track | Permission to control Music, which macOS asks for once |
| Atuin | Search Shell History (`atuin`), Failed Commands | [Atuin](https://atuin.sh) |
| Obsidian | Search Obsidian Notes (`notes`), Search Inside Obsidian Notes, New Obsidian Note, Open Daily Note | Obsidian. macOS may ask before Heme can read vaults in Documents or iCloud Drive. |
| System | Lock Screen, Sleep, Turn Off Displays, Toggle Dark Mode, Empty Trash, Eject Disks (`eject`) | Dark mode and trash: permission to control System Events and Finder, which macOS asks for once |

- **Kill Process:** Quit asks a process to stop, but an app closed this way does not offer to save open documents. Force Quit ends it at once. Processes owned by the system or another user cannot be stopped.
- **Google Chrome:** Full Disk Access applies to Heme and to every extension you turn on. Leave it off if you only want tabs. The newest visits can be missing from history until Chrome writes them to its history file.
- **Homebrew:** installs, upgrades and removals run in a Terminal window, so you can follow them and type a password. Search and upgrades use the package list from your last `brew update`.
- **GitHub:** lists are kept for a minute; Refresh in the ⌘K menu loads them again.

- **Open Ports:** shows ports that your own programs listen on. Seeing other users' and system programs needs administrator rights, which Heme does not ask for.
- **Apple Music:** searches and plays your own library and playlists. The Apple Music catalog is not available to scripts. Opening the list never starts Music; Play or Pause does.
- **Atuin:** reads the history database and never changes it. Return copies a command and never runs it. Passwords typed into past commands show up in search, just as they do in Atuin. Settings, under `[extensions.atuin]`: `db_path`, `terminal` (default `"Terminal"`) and `show_agents = true` to include commands run by coding agents.
- **Obsidian:** note search matches names and folders and shows the 200 most recently changed matches. Open Daily Note needs Obsidian's Daily notes plugin to be on.
- **System:** locking uses a macOS call that Apple does not document, so a future macOS version could break it.

To change one, copy its folder from `Heme.app/Contents/Resources/extensions/` into your extensions folder. A folder with the same id there replaces the built-in extension and has to be turned on itself. This works for the ones written in Lua; Kill Process, Google Chrome and Homebrew are compiled into Heme (`runtime = "builtin"`, which only shipped extensions can use).

## First Lua extension

Make a folder at `~/.config/heme/extensions/hello` (or under `$XDG_CONFIG_HOME/heme/extensions/hello` if `XDG_CONFIG_HOME` is set).

Create `extension.toml`:

<!-- first-lua-extension:start -->
```toml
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
<!-- first-lua-extension:end -->

Create `main.lua`:

<!-- first-lua-extension:lua:start -->
```lua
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
<!-- first-lua-extension:lua:end -->

Turn the extension on in Settings (⌘,) by choosing the Extensions row and switching Hello on, then search for `Say Hello` and press Enter. Typing after the command is open filters its items; press Enter on one to copy the greeting. To get every change of the search text in a `query` function instead, set `filter = "extension"` on the command.

## Manifest

`extension.toml` is TOML. Unknown keys are ignored so newer manifests still load in older Heme versions, except in `[permissions]`.

| Key | Required | Default | Meaning |
|---|---|---|---|
| `api` | yes | — | Protocol version. Must be `1`; a higher number says the extension needs a newer Heme. |
| `id` | yes | — | Lowercase letters, digits and hyphens, 1 to 64 characters. Must match the folder name. `heme-clipboard` is reserved for Heme's built-in Clipboard History. |
| `name` | yes | — | Non-empty name shown for the extension. |
| `description` | no | `""` | Short description. |
| `icon` | no | `puzzlepiece.extension` | An SF Symbol name, one emoji, or a relative file path inside the extension folder ending in `.png`, `.jpg`, `.jpeg`, `.icns` or `.svg`. Paths must be relative, must not contain `..` or empty components. |
| `runtime` | yes | — | `lua`, `typescript` or `exec`. |
| `entry` | yes | — | Relative path to the file that starts the extension. It must be a regular file inside the folder. For `exec` it must be executable (`chmod +x`). |
| `engine` | no | `auto` | TypeScript only: `auto`, `bun`, `node` or `deno`. `auto` tries Bun, then Node, then Deno. Node must be 22.18 or later (23.6 or later on 23.x). Ignored for other runtimes. |
| `args` | no | none | `exec` only: list of string arguments passed to the entry program. Ignored for other runtimes. |
| `build` | no | `""` | Text describing how to build an `exec` entry. Heme only shows it in the error for a non-executable entry; it never runs it. |
| `[permissions]` | no | no limits | What the extension may use; see [Permissions](#permissions). |
| `[[commands]]` | yes | — | At least one command table. |

Each `[[commands]]` entry has:

| Key | Required | Default | Meaning |
|---|---|---|---|
| `id` | yes | — | Non-empty command id, unique within the extension. It is sent as `command` in requests. |
| `title` | yes | — | Non-empty title shown in search. |
| `subtitle` | no | `""` | Secondary line in search. |
| `keyword` | no | `""` | Single word with no spaces, unique within the extension. Typing `keyword ` in search opens the command. |
| `icon` | no | extension `icon` | Same formats as the extension icon. |
| `view` | no | `list` | `list`, `detail`, `form` or `none`. |
| `filter` | no | `heme` | `heme` filters the list locally; `extension` sends a `query` request for every search change. |

Heme reads the direct child folders of the extensions folder. Folders whose names start with `.` are skipped, and symlinked folders are followed. A broken extension is reported next to the ones that loaded.

## Views

Every reply is an object with an optional `view` and optional `effects` (an array). `view` replaces the current view. Commands with `view = "none"` usually return only effects.

- **List**: `type = "list"`, `items` (required), optional `placeholder` and `empty`. An item has `id` and `title`, plus optional `subtitle`, `icon`, `accessory`, `keywords` (array of strings) and `actions`. Item ids must be unique. Titles and keywords match fuzzily, except that a keyword over 256 bytes has to contain the words that were typed. Lists over 5,000 items are cut and marked truncated by Heme.
- **Detail**: `type = "detail"`, `markdown` (required), optional `metadata` (`label`/`value` pairs) and `actions`. Italic Markdown is drawn upright, because Heme's UI library has no italic face yet.
- **Form**: `type = "form"`, `id`, `fields` and `submit_title` (all required). Each field has `id`, `label` and `type`: `text`, `multiline`, `password`, `checkbox` or `select`. Optional fields are `value`, `placeholder`, `required` and `error`. A `select` needs a non-empty `options` list of `{value, title}` objects with unique values, and its `value` must be one of them. Checkbox values are booleans; other values are strings. Field ids must be unique. Submitting sends the field values as an object keyed by field id.

In a multiline field, a click focuses it but does not move the caret; use the keyboard for that. Password fields have no undo. If Heme is hidden while a form has unsent changes, it keeps them and shows the form again the next time it opens.

An action has `id`, `title` and optional `effects`. Without `effects`, Heme sends an `action` request back to the extension with the command, action and selected item. With `effects`, Heme runs them itself. Action ids must be unique in their list.

Effects have a `type`:

- `open`: `target`, a URL with a valid scheme or an absolute or `~` path. `javascript:` and `data:` URLs, empty targets and control characters are rejected.
- `reveal`: `path`, an absolute or `~` path.
- `copy`: `text`.
- `toast`: `message` and `tone` (`info`, `success` or `error`).
- `push`: `view`, a nested view, at most 8 levels deep.
- `terminal`: `args`, a list of text that starts with a program, and optional `cwd`, an absolute or `~` folder. Heme quotes the arguments and runs the program in the user's terminal, set by `terminal` in `config.toml`. Control characters are rejected.
- `launch`: `app`, the name of an installed app, or a list of names to try in order.
- `pop`, `close`: no other fields.

For an extension with [permissions](#permissions), `open` refuses apps, scripts and other files that run. In a folder the extension can write to it only opens plain folders and common documents, images, audio and video; use `reveal` for the rest.

Errors in a reply name the path, such as `items[3].title is missing`. A request that was cancelled must still get exactly one answer; see [protocol.md](extensions/protocol.md#cancellation).

## Settings in config.toml

Settings for an extension are a table in Heme's `config.toml`:

<!-- settings-example:start -->
```toml
[extensions.typescript-github]
api_url = "https://api.github.com"
```
<!-- settings-example:end -->

Heme passes that table to the extension as the `settings` object in `initialize`; a missing table is `{}`. TOML strings, numbers, booleans, arrays and tables become JSON values. For example, the TypeScript example reads `api_url` from `[extensions.typescript-github]`; Lua reads `heme.settings`.

Edit these values in `config.toml`; Heme's Settings page only turns extensions on and off. A new extension stays off until it is switched on once. In Settings > Extensions, each switch turns that folder's extension on or off; the buttons are Open Extensions Folder, Open Log and Reload. Saved code and settings changes are picked up automatically or with Reload: the extension's next process uses the new code or settings, an open view offers ⌘R (on a form, ⌘R also clears typed values), and a running action or submit finishes on the old process first. Settings changes apply when the extension next starts, not to a running process. Do not have an extension write into its own folder: Heme treats that as a code change; use `data_dir` or `cache_dir` instead.

## Folders

| Path | Holds | Written by |
|---|---|---|
| `$XDG_CONFIG_HOME/heme/extensions/<id>/` or `~/.config/heme/extensions/<id>/` | Manifest, code and icons | You |
| `$XDG_CONFIG_HOME/heme/config.toml` or `~/.config/heme/config.toml` | Settings and other Heme settings | You |
| `~/Library/Application Support/heme/extensions.json` | Which extensions are on | Heme |
| `~/Library/Application Support/heme/extension-data/<id>/` | Saved data (`data_dir`) | The extension |
| `~/Library/Caches/heme/extensions/<id>/` | Disposable files (`cache_dir`) | The extension |
| `~/Library/Logs/heme/extensions/<id>.log` | stderr and stray stdout | Heme |

`initialize` gives the extension its `data_dir` and `cache_dir` paths. Heme never writes inside an extension's folder.

## Debugging

stdout carries only protocol lines. Write diagnostics to stderr: use `print` or `heme.log` in Lua, `console.log`, `info`, `warn`, `error` or `debug` with the TypeScript SDK (all go to stderr), or stderr in an executable. Lines on stdout without `"jsonrpc"` are logged, cut to 4 KiB, and skipped.

stderr is appended to `~/Library/Logs/heme/extensions/<id>.log`. Follow it with `tail -f` while testing. When a request fails, Heme shows the error and the last lines of that log. For Lua, Heme's own binary can run the host directly on stdin and stdout with `/Applications/Heme.app/Contents/MacOS/heme --extension-host lua <folder>`.

## Choosing a language

| Language | Needs on the Mac | Trade-offs |
|---|---|---|
| Lua | Nothing extra; Heme has a built-in Lua 5.1 host | Smallest setup and no runtime install. Standard libraries such as `io`, `os`, `require` and `coroutine` are not available; callbacks have 50 million steps and 64 MiB of memory; file reads and program/HTTP output have size caps. Good for small commands that call files, programs or HTTP through `heme.*`. |
| TypeScript | Bun, Node 22.18 or later (23.6 or later on 23.x), or Deno on PATH | Copy `sdk/typescript/heme.ts` into the extension folder; the same file runs on Bun, Node and Deno and handles framing, cancellation, stderr and types. Async `fetch` and JSON are easy. Needs a runtime installed and starts slower than a compiled executable. |
| Executable | A program for this Mac, built in any language (for example Blood, Rust, Go or shell) | Stands alone with no runtime dependency and starts fast. You must implement the JSON-RPC protocol yourself and rebuild for each platform and architecture. The entry file must be executable; `args` are passed to it. |

A TypeScript manifest can set `engine = "bun"`, `"node"` or `"deno"` to pick one; `auto` tries Bun, then Node, then Deno.

## Permissions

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

The Extension Store shows this list before you install, and asks again before it gives an extension full access or an update asks for more. If the download asks for something else, Heme refuses it.

Lua functions check these rules themselves. Programs a Lua extension runs, and extensions written in TypeScript or as an executable, run under macOS's `sandbox-exec`, and so does anything they start. If it is missing, they do not run. Inside it:

- `http` does not apply, because macOS cannot limit access by site. Use `network = true`.
- Most environment variables are removed. `TMPDIR` points to the extension's cache folder, but `mktemp` ignores it; pass it a path.
- The clipboard, the Keychain, notifications, the calendar, other apps and `open` are out of reach. Use effects instead.

Two permissions deserve care. A program in `terminal` runs outside the sandbox with arguments the extension picks, and `ssh` can be told to run other programs. An app in `launch` runs normally too.

A crashing extension only stops its own process, and its log still shows what happened.

## Where tokens should go

Do not put tokens in `config.toml`: people sync dotfiles and commit them. Use an environment variable, a command-line tool that is already signed in (for example `gh auth token`), or the macOS Keychain (for example through `security find-generic-password`). The TypeScript example reads `GITHUB_TOKEN` or `GH_TOKEN`, falls back to `gh auth token`, and sends a token only when the API address is `https`. Do not log tokens.

## Compiled extensions

Build a compiled extension on the Mac that will run it. macOS blocks unsigned downloaded programs, and a binary built for the wrong architecture will not run. Ship or keep the source and build it locally; Heme's `build` manifest field is only shown as a hint and is never run by Heme. Make the entry file executable with `chmod +x`.
