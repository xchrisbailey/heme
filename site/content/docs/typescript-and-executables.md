---
title: TypeScript & Executables
order: 7
chapter: "07"
group: "extensions"
summary: Ship async TypeScript extensions with the zero-dependency SDK or fast native executables written in Blood, Rust, or Go — plus debugging tips.
prev_path: /docs/lua-extensions/
prev_title: Lua Extensions
next_path: /docs/protocol/
next_title: Protocol v1
---

## TypeScript Extensions

Set `runtime = "typescript"` and copy `sdk/typescript/heme.ts` next to your `main.ts`. The single SDK file has zero dependencies and runs unchanged on **Bun**, **Node 22.18+** (`23.6+` on `23.x`), and **Deno**.

```toml title="extension.toml"
api = 1
id = "typescript-github"
name = "GitHub Repositories"
description = "Search public GitHub repositories and read their READMEs"
icon = "globe"
runtime = "typescript"
entry = "main.ts"
engine = "auto" # "auto" | "bun" | "node" | "deno"

[[commands]]
id = "search"
title = "Search GitHub Repositories"
keyword = "gh"
view = "list"
filter = "extension"
```

When `engine = "auto"` (the default), Heme probes `bun`, then `node`, then `deno` on `PATH`.

### Using `sdk/typescript/heme.ts`

`serve(handlers)` handles newline-delimited JSON-RPC framing, UTF-8 streaming, `initialize`, `shutdown`, and `cancel` (via `AbortSignal`, automatically replying with `-32800 "Request cancelled"`). It also redirects `console.log`, `info`, `warn`, and `debug` to stderr so stdout never gets corrupted.

Each handler receives `(params, context)`:

| Field | Type | Meaning |
| --- | --- | --- |
| `context.signal` | `AbortSignal` | Aborts when Heme sends `cancel` |
| `context.settings` | `Settings` | `[extensions.<id>]` table from `config.toml` |
| `context.paths` | `{ data, cache }` | Persistent data and disposable cache directories |
| `context.appearance` | `string` | Current launcher appearance (e.g. `"dark"`) |

```ts title="main.ts"
import { serve } from "./heme.ts";

serve({
  async query({ text }, { signal, settings }) {
    const base =
      typeof settings.api_url === "string" && settings.api_url.trim()
        ? settings.api_url.trim().replace(/\/+$/, "")
        : "https://api.github.com";

    const res = await fetch(
      `${base}/search/repositories?q=${encodeURIComponent(text)}`,
      { headers: { "User-Agent": "heme-extension" }, signal },
    );
    const data = await res.json();

    return {
      view: {
        type: "list",
        items: (data.items ?? []).map((repo: any) => ({
          id: String(repo.id),
          title: repo.full_name,
          subtitle: repo.description ?? "",
          actions: [
            { id: "open", title: "Open", effects: [{ type: "open", target: repo.html_url }] },
          ],
        })),
      },
    };
  },
});
```

> [!TIP]
> Look at `examples/typescript-github/main.ts` for a complete example that reads `GITHUB_TOKEN` / `GH_TOKEN`, falls back to `gh auth token`, sends bearer auth only over `https://`, and pushes README detail views on <kbd>↵</kbd>.

## Native Executables (`runtime = "exec"`)

For maximum startup speed and zero runtime dependencies, ship a compiled program in Blood, Rust, Go, or even a shell script:

```toml title="examples/blood-units/extension.toml"
api = 1
id = "blood-units"
name = "Unit Converter"
description = "Convert length, mass, temperature and data units"
icon = "ruler"
runtime = "exec"
entry = "bin/heme-units"
build = "blood build blood_units.main --release -o bin/heme-units"

[[commands]]
id = "convert"
title = "Convert Units"
keyword = "unit"
view = "list"
filter = "extension"
```

Checklist for `exec` extensions:

1. Compile on the target Mac (`arm64` for Apple Silicon) so macOS Gatekeeper won't block an unsigned download.
2. Make the entry executable: `chmod +x bin/heme-units`.
3. Pass any fixed startup flags through `args = ["--flag"]` in `extension.toml`.
4. Read one JSON-RPC line at a time from stdin, write one line ending in `\n` to stdout, flush immediately, and exit cleanly when stdin closes.

`build` is purely informational — Heme displays it when the entry isn't executable, and never runs it.

## Debugging

**stdout is sacred.** Diagnostics belong exclusively on stderr:

- **Lua:** `print(...)` or `heme.log(...)`
- **TypeScript SDK:** `console.log`, `info`, `warn`, `error`, or `debug` (all routed to stderr)
- **Executables:** write directly to stderr

Any line on stdout that does not contain `"jsonrpc"` is truncated to 4 KiB, logged, and skipped.

Follow an extension's live log while testing:

```sh
tail -f ~/Library/Logs/heme/extensions/<id>.log
```

When a request fails, Heme surfaces both the error message and the tail of that log file directly inside the launcher.
