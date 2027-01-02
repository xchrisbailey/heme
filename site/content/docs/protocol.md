---
title: Protocol v1
order: 10
chapter: "10"
group: "extensions"
summary: Wire-level JSON-RPC 2.0 specification covering lifecycle, cancellation, payloads, errors, and hard limits.
prev_path: /docs/typescript-and-executables/
prev_title: TypeScript & Executables
---

Heme talks to every extension over stdin and stdout using **JSON-RPC 2.0**, one UTF-8 JSON object per line. Each line must be at most **4 MiB** and end with `\n`. Requests use integer ids.

The host writes `initialize` first and waits for `{}` before sending any other message. Afterward, requests run sequentially: Heme writes a request and waits for its response before sending the next. `cancel` and `shutdown` are notifications and have no reply.

```mermaid
sequenceDiagram
  participant H as Heme Host
  participant E as Extension
  H->>E: initialize (id=1)
  E-->>H: result {} (id=1)
  H->>E: open (id=2)
  E-->>H: Reply view + effects (id=2)
  H->>E: query (id=3)
  H->>E: cancel (id=3)
  E-->>H: error -32800 (id=3)
  H->>E: action / submit (id=4)
  E-->>H: Reply view + effects (id=4)
  H->>E: shutdown (notification)
```

stdout is strictly reserved for protocol lines. Stray text without `"jsonrpc"` is logged (cut to 4 KiB) and skipped. A line containing `"jsonrpc"` that is malformed, lacks a matching integer id, or exceeds 4 MiB terminates the pending request with an error. Unexpected extra object fields are ignored. The extension must exit when stdin closes.

## Messages

| Method | Params | Reply |
| --- | --- | --- |
| `initialize` | `api`, `heme_version`, `extension_id`, `settings`, `data_dir`, `cache_dir`, `appearance` | `{}` |
| `open` | `command`, `query` | `Reply` |
| `query` | `command`, `text` | `Reply` |
| `action` | `command`, `action`, optional `item` | `Reply` |
| `submit` | `command`, `form`, `values` | `Reply` |
| `cancel` (notification) | `id` | none |
| `shutdown` (notification) | none | none |

### Example Requests

```json
{"jsonrpc":"2.0","method":"initialize","params":{"api":1,"heme_version":"0.3.10","extension_id":"github-prs","settings":{"api_url":"https://api.github.com"},"data_dir":"/Users/you/Library/Application Support/heme/extension-data/github-prs","cache_dir":"/Users/you/Library/Caches/heme/extensions/github-prs","appearance":"dark"},"id":1}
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

`cancel` is a notification and receives no reply of its own. However, the **cancelled request must still return exactly one answer** (either a `result` or an `error`) with its original `id`:

```json
{"jsonrpc":"2.0","error":{"code":-32800,"message":"Request cancelled"},"id":3}
```

Heme ignores the payload of a cancelled request and never surfaces it in the UI; the reply simply lets the host advance to the next queued request.

- Sending a second response for the same `id` is logged as an unknown id.
- Failing to reply still hits the original request deadline — queued requests fail with the timeout error (for example `The extension did not answer within 10 seconds`) and Heme terminates the process.
- A malformed JSON-RPC line on a cancelled reply ends the session as usual.

## Replies & Errors

A successful response sets `result` to a `Reply` object with optional `view` and optional `effects`. Errors use the standard JSON-RPC `error` object:

```json
{"jsonrpc":"2.0","result":{"effects":[{"type":"toast","message":"Saved","tone":"success"},{"type":"pop"}]},"id":4}
```

```json
{"jsonrpc":"2.0","error":{"code":-32602,"message":"Unknown command"},"id":6}
```

Unknown view, field, effect, or tone types fail decoding with path-qualified errors (such as `items[3].title is missing`). See [Views, Actions & Effects](/docs/extension-views/) for every supported schema.

## Limits & Timeouts

| Limit | Value |
| --- | --- |
| Single protocol message | `4 MiB` |
| Stray non-JSON-RPC stdout line logged | `4 KiB` |
| Markdown detail document | `512 KiB` (cut at line end with notice) |
| Markdown table columns | `32` (wider tables render as plain text) |
| Items in a list | `5,000` |
| Maximum `push` stack depth | `8` |
| Concurrent live extension processes | `4` |
| `initialize` timeout | `5 s` |
| `open`, `query` | spinner after `300 ms`, timeout after `10 s` |
| `action`, `submit` timeout | `60 s` |
| Idle process shutdown | `5 minutes` |
