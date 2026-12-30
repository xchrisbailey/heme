# Heme extension protocol v1

Heme talks to every extension over stdin and stdout using JSON-RPC 2.0, one UTF-8 JSON object per line. Each message is at most 4 MiB and ends with `\n`. Requests use integer ids.

The host writes `initialize` first and waits for its reply before sending anything else. After that, requests are sent one at a time: the host writes a request and reads until its reply arrives. `cancel` and `shutdown` are notifications and have no reply.

stdout is only for protocol lines. An extension writes diagnostics to stderr. Stray text without `"jsonrpc"` is logged, cut to 4 KiB, and skipped. A line containing `"jsonrpc"` that is not a valid response with an integer id, a line over 4 MiB, or a response with an unknown id ends the pending request with an error. Unexpected extra object fields are ignored. The extension exits when stdin closes.

## Messages

| Method | Params | Reply |
|---|---|---|
| `initialize` | `api`, `heme_version`, `extension_id`, `settings`, `data_dir`, `cache_dir`, `appearance` | `{}` |
| `open` | `command`, `query` | `Reply` |
| `query` | `command`, `text` | `Reply` |
| `action` | `command`, `action`, optional `item` | `Reply` |
| `submit` | `command`, `form`, `values` | `Reply` |
| `cancel` (notification) | `id` | none |
| `shutdown` (notification) | none | none |

`settings` is a JSON object from the extension's config. `submit` values is a JSON object keyed by field id; values are strings, or booleans for checkboxes.

```json
{"jsonrpc":"2.0","method":"initialize","params":{"api":1,"heme_version":"0.2.1","extension_id":"github-prs","settings":{"token":"abc"},"data_dir":"/Users/you/Library/Application Support/heme/extension-data/github-prs","cache_dir":"/Users/you/Library/Caches/heme/extensions/github-prs","appearance":"dark"},"id":1}
```

```json
{"jsonrpc":"2.0","method":"open","params":{"command":"search","query":"fix login"},"id":2}
```

```json
{"jsonrpc":"2.0","method":"query","params":{"command":"search","text":"login"},"id":3}
```

```json
{"jsonrpc":"2.0","method":"action","params":{"command":"search","action":"open","item":"pr-42"},"id":4}
```

```json
{"jsonrpc":"2.0","method":"submit","params":{"command":"new-issue","form":"issue","values":{"title":"Fix login","private":false}},"id":5}
```

```json
{"jsonrpc":"2.0","method":"cancel","params":{"id":3}}
```

```json
{"jsonrpc":"2.0","method":"shutdown"}
```

## Cancellation

`cancel` is a notification and has no reply. The cancelled request must still get exactly one answer: a result or an error with the same `id`. Heme ignores its content (the TypeScript SDK sends error `-32800`, `"Request cancelled"`) and does not report the cancelled request to the UI; the answer only lets Heme finish that request and send the next queued one. A second answer for the same id is treated as an unknown id and logged.

If the answer never comes, the cancelled request still hits its original deadline. When it does, queued requests fail with the timeout reason (for example `The extension did not answer within 10 seconds`) and Heme stops the extension process. An answer must still be a valid JSON-RPC response or error for the cancelled id: a malformed line containing `"jsonrpc"` ends the session as usual.

## Replies

A successful response has `result`, a `Reply` object with an optional `view` and optional `effects`. `view` replaces the current view; `effects` run in order. Errors use the standard JSON-RPC error object.

```json
{"jsonrpc":"2.0","result":{"view":{"type":"list","placeholder":"Search pull requests","empty":"Nothing found","items":[{"id":"pr-42","title":"Fix login","subtitle":"#42 by alex","icon":"arrow.triangle.pull","accessory":"Open","keywords":["login","fix"],"actions":[{"id":"open","title":"Open in browser","effects":[{"type":"open","target":"https://github.com/x/y/pull/42"}]},{"id":"refresh","title":"Refresh"}]}]}},"id":2}
```

```json
{"jsonrpc":"2.0","result":{"view":{"type":"detail","markdown":"# Fix login\n\nDetails here.","metadata":[{"label":"Author","value":"alex"}],"actions":[{"id":"copy","title":"Copy link","effects":[{"type":"copy","text":"https://example.com"}]},{"id":"back","title":"Back","effects":[{"type":"pop"}]}]},"effects":[{"type":"toast","message":"Loaded","tone":"success"}]},"id":3}
```

```json
{"jsonrpc":"2.0","result":{"view":{"type":"form","id":"issue","submit_title":"Create issue","fields":[{"id":"title","label":"Title","type":"text","value":"Fix login","placeholder":"Short title","required":true},{"id":"body","label":"Body","type":"multiline","placeholder":"Details"},{"id":"token","label":"Token","type":"password","error":"Required"},{"id":"private","label":"Private","type":"checkbox","value":false},{"id":"kind","label":"Kind","type":"select","value":"bug","options":[{"value":"bug","title":"Bug"},{"value":"feature","title":"Feature"}]}]}},"id":4}
```

```json
{"jsonrpc":"2.0","result":{"effects":[{"type":"reveal","path":"/tmp/report.pdf"},{"type":"push","view":{"type":"detail","markdown":"Nested","actions":[{"id":"close","title":"Close","effects":[{"type":"close"}]}]}},{"type":"toast","message":"Done","tone":"info"},{"type":"toast","message":"Failed","tone":"error"}]},"id":5}
```

```json
{"jsonrpc":"2.0","error":{"code":-32602,"message":"Unknown command"},"id":6}
```

### Views

Every view has `type`: `list`, `detail` or `form`.

- `list`: `items` (required), optional `placeholder` and `empty`. An item has `id` and `title`, with optional `subtitle`, `icon`, `accessory`, `keywords` and `actions`. Lists longer than 5,000 items are cut and marked truncated. Item ids must be unique.
- `detail`: `markdown`, optional `metadata` (`label` and `value` pairs) and `actions`.
- `form`: `id`, `fields` and `submit_title`. Each field has `id`, `label` and `type`: `text`, `multiline`, `password`, `checkbox` or `select`, with optional `value`, `placeholder`, `required` and `error`. A `select` needs a non-empty `options` list of `{value, title}` objects with unique values; its own `value`, when present, must be one of them. A checkbox value is a boolean; all other values are strings. Field ids must be unique.

An action has `id` and `title`, and optional `effects`. With `effects`, Heme runs them directly; without, Heme sends `action` back to the extension. Action ids must be unique within their list.

### Effects

Each effect has `type`:

- `open`: `target`, a URL with a valid scheme or an absolute or `~` path. `javascript:` and `data:` URLs, empty targets and control characters are rejected.
- `reveal`: `path`, an absolute or `~` path.
- `copy`: `text`.
- `toast`: `message` and `tone` (`info`, `success` or `error`).
- `push`: `view`, nested at most 8 levels deep. Heme filters a pushed list itself, even when the command uses `filter = "extension"`.
- `terminal`: `args`, a list of text that starts with a program, and optional `cwd`, an absolute or `~` folder. Heme quotes the arguments and runs the program in the user's terminal, set by `terminal` in `config.toml`. Control characters are rejected.
- `launch`: `app`, the name of an installed app, or a list of names to try in order.
- `pop`, `close`: no other fields.

For an extension with [permissions](../extensions.md#permissions), `open` refuses apps, scripts and other files that run. In a folder the extension can write to it only opens plain folders and common documents, images, audio and video; use `reveal` for the rest.

An unknown view, field, effect or tone type is an error. Decoding errors name the path, for example `items[3].title is missing` or `items[3].actions[0].effects[1].type "zap" is not known`.

## Limits

| Limit | Value |
|---|---|
| One message | 4 MiB |
| Markdown document | 512 KiB; cut at a line end with a "Document cut at 512 KB" notice |
| Markdown table columns | 32; wider tables are shown as plain text |
| Items in a list | 5,000 |
| Live extension processes | 4 |
| `initialize` timeout | 5 s |
| `open`, `query` | spinner after 300 ms, stopped after 10 s |
| `action`, `submit` timeout | 60 s |
| Idle shutdown | 5 minutes |

## Lua host

Extensions with `runtime = "lua"` run under Heme's built-in Lua host, which speaks this protocol on stdin and stdout. See [lua.md](lua.md) for the `heme` functions, limits and Lua notes.
