# Lua extensions

Heme runs `runtime = "lua"` extensions with its built-in Lua 5.1 host (`heme --extension-host lua <folder>`). The host speaks the [extension protocol](protocol.md) on stdin and stdout and loads the manifest's `entry` file (`main.lua`).

An extension defines global functions that return a `Reply` table shaped like the protocol's `Reply`:

- `open(command, query)` and `query(command, text)` must return a table.
- `action(command, action, item)` and `submit(command, form, values)` may return a table or nothing. Returning nothing is the same as `{}`.
- `submit` receives the form's `values` as a Lua table keyed by field id, for example `values.title` and `values.private`.
- A missing callback is an error naming the function, for example `main.lua does not define action(command, action, item)`.

These parts of standard Lua are not available: `require`, `io`, `os`, `coroutine`, `debug`, `package`, `load`, `loadstring`, `dofile` and `loadfile`. `error("message")` and runtime errors do not include line numbers; errors report the message plus the entry file name (for example `main.lua: message`). `print` and `heme.log` write to stderr, never stdout.

## The `heme` table

| Name | Arguments | Returns |
|---|---|---|
| `heme.run` | table `{ cmd, args, stdin, timeout }` | `{ status, stdout, stderr }`, or `nil, message` |
| `heme.http` | table `{ url, method, headers, body, timeout }` | `{ status, headers, body }`, or `nil, message` |
| `heme.read_file` | `path` | string contents, or `nil, message` |
| `heme.write_file` | `path, contents` | `true`, or `nil, message` |
| `heme.list_dir` | `path` | array of `{ name, kind }`, or `nil, message` |
| `heme.json_encode` | `value` | JSON string |
| `heme.json_decode` | `text` | Lua value, or `nil, message` |
| `heme.env` | `name` | string value, or `nil` |
| `heme.calendar_events` | `{ days }` | array of events, or `nil, message, reason` |
| `heme.now` | none | seconds since the Unix epoch as a number |
| `heme.log` | any values | nothing; writes one line to stderr |
| `heme.settings` | none (value) | settings table from `initialize` |
| `heme.data_dir` | none (value) | extension data folder path from `initialize` |
| `heme.cache_dir` | none (value) | extension cache folder path from `initialize` |
| `heme.version` | none (value) | Heme's version as text; `nil` before the `terminal` and `launch` effects existed |

`heme.run` runs a program directly, with no shell. `cmd` is a program name looked up on `PATH` or a path; `args` is an array of strings; `stdin` is an optional string; `timeout` is in seconds (default 30). `status` is the exit code (`128 + signal` when killed by a signal). Each of `stdout` and `stderr` is capped at 8 MiB. A program that cannot start or times out returns `nil, message`.

`heme.http` uses `/usr/bin/curl`. `url` must use `http` or `https`; `method` is optional (for example `"GET"`, `"POST"`, `"HEAD"`); `headers` is a table mapping header names to values; `body` is an optional string; `timeout` is in seconds (default 30). It follows at most 5 redirects and returns only the last response's headers, with lowercase header names. A POST body without a `Content-Type` header is sent as `application/x-www-form-urlencoded`. The response body is capped at 8 MiB. Network and transport failures return `nil, message`; invalid arguments (such as a header value containing a newline) raise a Lua error.

`heme.calendar_events` returns the events from the start of today through `days` days (1 to 366, default 14), soonest first, with each occurrence of a repeating event listed separately. It needs `calendar = true` under `[permissions]` and Heme 0.3.8; it is `nil` in older versions. It only reads. Each event has:

| Field | Value |
|---|---|
| `id` | text, different for each occurrence |
| `title`, `calendar`, `location`, `url`, `notes` | text, empty when not set; `notes` is cut at about 4,000 characters |
| `starts`, `ends` | local time as text, such as `"2026-12-30T14:00"` |
| `starts_at`, `ends_at` | seconds since the Unix epoch |
| `day` | days from today: `0` is today, and an event that began earlier is negative |
| `all_day`, `repeats`, `declined`, `canceled` | `true` or `false` |

`reason` is `"waiting"` while macOS is still asking the person, `"denied"` when they said no (**System Settings → Privacy & Security → Calendars**), `"permission"` when the extension does not list `calendar`, and `"failed"` otherwise. The first call waits up to 5 seconds for an answer.

`heme.read_file` reads regular files up to 64 MiB. `heme.write_file` writes atomically and does not create parent folders. `heme.list_dir` returns entries sorted by name with `kind` one of `"file"`, `"dir"`, `"symlink"` or `"other"`.

`heme.json_encode` encodes a Lua value. An empty table becomes `[]` for keys `items`, `actions`, `effects`, `keywords`, `metadata`, `fields` and `options`, and `{}` elsewhere. Non-empty tables must be either arrays with consecutive integer keys from 1 or objects with string keys; mixed, sparse or unsupported keys, cycles, nesting deeper than 64 levels and NaN/infinity raise a Lua error. Integral numbers encode without `.0`. Invalid UTF-8 is replaced with `U+FFFD`. `heme.json_decode` returns `nil, message` for invalid JSON; JSON `null` is omitted from objects and leaves a hole at its index in arrays.

For an extension with [permissions](../extensions.md#permissions), a file, program or site it does not list returns `nil, message`, and `heme.env` returns `nil`. `cmd` must match an entry in `run` exactly, and `heme.http` checks each redirect and refuses a `Host` header.

Misuse such as passing the wrong argument type raises a Lua error; runtime failures such as a missing file, a program that cannot start, a timeout, a network failure or bad JSON return `nil, message`.

## Limits

Each callback and the initial load run with 50,000,000 execution steps and 64 MiB of Lua memory. Captured program output and HTTP response bodies are capped at 8 MiB per stream, file reads at 64 MiB, JSON nesting at 64 levels, and one protocol message at 4 MiB. The default `heme.run` and `heme.http` timeout is 30 seconds.