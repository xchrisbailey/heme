---
title: Lua Extensions
order: 8
chapter: "08"
group: "extensions"
summary: Use Heme's zero-install built-in Lua 5.1 host, the complete heme.* API table, JSON encoding rules, and safety limits.
prev_path: /docs/extension-views/
prev_title: Views, Actions & Effects
next_path: /docs/typescript-and-executables/
next_title: TypeScript & Executables
---

Extensions with `runtime = "lua"` run under Heme's built-in Lua 5.1 host (`heme --extension-host lua <folder>`). There is nothing extra to install on the Mac.

The host loads your manifest's `entry` file (usually `main.lua`) and calls global functions matching protocol requests.

## Callbacks

| Function | Return requirement |
| --- | --- |
| `open(command, query)` | Must return a `Reply` table |
| `query(command, text)` | Must return a `Reply` table |
| `action(command, action, item)` | Returns a `Reply` table or nothing (`{}`) |
| `submit(command, form, values)` | Returns a `Reply` table or nothing (`{}`) |

`submit` receives `values` as a Lua table keyed by field id (for example `values.title` and `values.private`). If a required callback is missing, Heme reports the exact signature, such as `main.lua does not define action(command, action, item)`.

## Restricted Standard Library

These parts of standard Lua are intentionally unavailable:

```text
require  io  os  coroutine  debug  package  load  loadstring  dofile  loadfile
```

Runtime errors and `error("message")` report the message plus the entry file name (for example `main.lua: message`). `print` and `heme.log` write strictly to stderr so stdout stays clean for JSON-RPC.

## The `heme` Table

| Name | Arguments | Returns |
| --- | --- | --- |
| `heme.run` | `{ cmd, args, stdin, timeout }` | `{ status, stdout, stderr }`, or `nil, message` |
| `heme.http` | `{ url, method, headers, body, timeout }` | `{ status, headers, body }`, or `nil, message` |
| `heme.read_file` | `path` | string contents, or `nil, message` |
| `heme.write_file` | `path, contents` | `true`, or `nil, message` |
| `heme.list_dir` | `path` | array of `{ name, kind }`, or `nil, message` |
| `heme.json_encode` | `value` | JSON string |
| `heme.json_decode` | `text` | Lua value, or `nil, message` |
| `heme.env` | `name` | string value, or `nil` |
| `heme.calendar_events` | `{ days }` | array of events, or `nil, message, reason` |
| `heme.now` | none | Unix epoch seconds as a number |
| `heme.log` | any values | nothing; writes one line to stderr |
| `heme.version` | value | Heme's version as text, or `nil` before 0.3.5 |
| `heme.settings` | value | settings table from `config.toml` |
| `heme.data_dir` | value | persistent data folder (`data_dir`) |
| `heme.cache_dir` | value | disposable cache folder (`cache_dir`) |

### Key Behavior Notes

- **`heme.run`** executes programs directly with **no shell**. `status` is the exit code (`128 + signal` when killed by a signal). Each stream (`stdout`/`stderr`) is capped at 8 MiB; default `timeout` is 30 seconds.
- **`heme.http`** uses `/usr/bin/curl` for `http`/`https` URLs, follows at most 5 redirects, lowercases response header names, and caps response bodies at 8 MiB. A `POST` body without `Content-Type` defaults to `application/x-www-form-urlencoded`. Newlines in headers raise a Lua error.
- **`heme.read_file`** reads regular files up to 64 MiB.
- **`heme.write_file`** writes atomically (temp file + rename) and does **not** create parent folders.
- **`heme.list_dir`** returns entries sorted by name with `kind` as `"file"`, `"dir"`, `"symlink"`, or `"other"`.
- **`heme.json_encode`** encodes empty tables as `[]` for protocol array keys (`items`, `actions`, `effects`, `keywords`, `metadata`, `fields`, `options`) and `{}` everywhere else. Non-empty tables must be strict arrays (`1..n`) or string-keyed objects; mixed/sparse keys, cycles, nesting deeper than 64, and NaN/infinity raise errors. Invalid UTF-8 becomes `U+FFFD`.
- **`heme.json_decode`** returns `nil, message` on invalid JSON; JSON `null` is omitted from objects and leaves a hole at its index in arrays.

For an extension with [permissions](/docs/extensions/#permissions), a file, program, or site it does not list returns `nil, message`, and `heme.env` returns `nil`. `cmd` must match an entry in `run` exactly, and `heme.http` checks each redirect and refuses a `Host` header.

Wrong argument types raise Lua errors; runtime failures (missing file, timeout, network error, bad JSON) return `nil, message`.

## Calendar events

`heme.calendar_events` returns the events from the start of today through `days` days (1 to 366, default 14), soonest first, with each occurrence of a repeating event listed separately. It needs `calendar = true` under `[permissions]` and Heme 0.3.8; it is `nil` in older versions. It only reads. Each event has:

| Field | Value |
| --- | --- |
| `id` | text, different for each occurrence |
| `title`, `calendar`, `location`, `url`, `notes` | text, empty when not set; `notes` is cut at about 4,000 characters |
| `starts`, `ends` | local time as text, such as `"2026-12-30T14:00"` |
| `starts_at`, `ends_at` | seconds since the Unix epoch |
| `day` | days from today: `0` is today, and an event that began earlier is negative |
| `all_day`, `repeats`, `declined`, `canceled` | `true` or `false` |

`reason` is `"waiting"` while macOS is still asking the person, `"denied"` when they said no (**System Settings → Privacy & Security → Calendars**), `"permission"` when the extension does not list `calendar`, and `"failed"` otherwise. The first call waits up to 5 seconds for an answer.

## Limits

| Limit | Value |
| --- | --- |
| Execution steps per load / callback | `50,000,000` |
| Lua heap memory | `64 MiB` |
| `heme.run` stdout / stderr | `8 MiB` each |
| `heme.http` response body | `8 MiB` |
| `heme.read_file` | `64 MiB` |
| JSON nesting depth | `64` levels |
| Protocol message size | `4 MiB` |
| Default `run` / `http` timeout | `30 s` |

## Pattern: Persistent Bookmarks

This pattern (adapted from `examples/lua-bookmarks`) stores JSON safely in `heme.data_dir` without clobbering an unreadable file, and pairs a `list` command with a `form` command:

```lua title="examples/lua-bookmarks/main.lua"
local function data_file()
  return heme.data_dir .. "/bookmarks.json"
end

local function load_bookmarks()
  local text, read_err = heme.read_file(data_file())
  if text == nil then
    -- Refuse to overwrite an existing unreadable file.
    for _, entry in ipairs(heme.list_dir(heme.data_dir) or {}) do
      if entry.name == "bookmarks.json" then
        return nil, "Could not read bookmarks: " .. tostring(read_err)
      end
    end
    return {}, nil
  end
  return heme.json_decode(text)
end

local function save_bookmarks(bookmarks)
  return heme.write_file(data_file(), heme.json_encode(bookmarks))
end
```

Test your Lua extension directly from the terminal by speaking JSON-RPC to the host:

```sh
/Applications/Heme.app/Contents/MacOS/heme --extension-host lua ~/.config/heme/extensions/hello
```
