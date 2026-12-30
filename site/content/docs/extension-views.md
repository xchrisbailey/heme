---
title: Views, Actions & Effects
order: 7
chapter: "07"
group: "extensions"
summary: Return lists, GFM Markdown detail views, validated forms, inline or callback actions, and composable navigation effects.
prev_path: /docs/extensions/
prev_title: Extensions Overview
next_path: /docs/lua-extensions/
next_title: Lua Extensions
---

Every `open`, `query`, `action`, and `submit` reply returns an object with an optional `view` and an optional `effects` array. Returning `view` replaces the current view; `effects` run in order. Commands declared with `view = "none"` typically return only `effects`.

Errors in a reply name the exact offending path — for example `items[3].title is missing` or `items[3].actions[0].effects[1].type "zap" is not known`.

## List View

```json
{
  "type": "list",
  "placeholder": "Search pull requests",
  "empty": "Nothing found",
  "items": [
    {
      "id": "pr-42",
      "title": "Fix login",
      "subtitle": "#42 by alex",
      "icon": "arrow.triangle.pull",
      "accessory": "Open",
      "keywords": ["login", "fix"],
      "actions": [
        { "id": "open", "title": "Open in browser", "effects": [{ "type": "open", "target": "https://github.com/x/y/pull/42" }] },
        { "id": "refresh", "title": "Refresh" }
      ]
    }
  ]
}
```

- `items` is required; item `id` values must be unique.
- Optional item fields: `subtitle`, `icon`, `accessory`, `keywords` (string array), and `actions`. Titles and keywords match fuzzily, except that a keyword over 256 bytes has to contain the words that were typed.
- Lists longer than **5,000 items** are truncated and marked as truncated by Heme.
- With `filter = "heme"`, Heme filters items locally without spawning extra requests. With `filter = "extension"`, every query change fires a `query` request.
- A list pushed via the `push` effect always filters locally, even if the parent command uses `filter = "extension"`.

## Detail View

```json
{
  "type": "detail",
  "markdown": "# Fix login\n\n- Fixes token refresh\n- Adds regression test",
  "metadata": [
    { "label": "Author", "value": "alex" },
    { "label": "Status", "value": "Open" }
  ],
  "actions": [
    { "id": "copy", "title": "Copy link", "effects": [{ "type": "copy", "text": "https://example.com" }] },
    { "id": "back", "title": "Back", "effects": [{ "type": "pop" }] }
  ]
}
```

- `markdown` is required and rendered natively with Heme's GFM Markdown engine (headings, lists, task markers, blockquotes, code blocks, tables).
- Optional `metadata` renders labeled key/value pairs alongside the document.
- Documents larger than **512 KiB** are cut at a line boundary with a `"Document cut at 512 KB"` notice.
- Tables wider than **32 columns** fall back to plain text.

## Form View

```json
{
  "type": "form",
  "id": "issue",
  "submit_title": "Create issue",
  "fields": [
    { "id": "title", "label": "Title", "type": "text", "placeholder": "Short title", "required": true },
    { "id": "body", "label": "Body", "type": "multiline", "placeholder": "Details" },
    { "id": "token", "label": "Token", "type": "password", "error": "Required" },
    { "id": "private", "label": "Private", "type": "checkbox", "value": false },
    {
      "id": "kind",
      "label": "Kind",
      "type": "select",
      "value": "bug",
      "options": [
        { "value": "bug", "title": "Bug" },
        { "value": "feature", "title": "Feature" }
      ]
    }
  ]
}
```

- Required form fields: `id`, `fields`, `submit_title`.
- Every field needs unique `id`, `label`, and `type`: `text`, `multiline`, `password`, `checkbox`, or `select`.
- Optional field keys: `value`, `placeholder`, `required`, and `error`.
- `select` requires a non-empty `options` list of `{ value, title }` objects with unique values; its `value`, if present, must match one of them.
- `checkbox` values are booleans; all other field values are strings.
- Submitting sends `values` as a JSON object keyed by field id (e.g. `{ "title": "Fix login", "private": false }`).

> [!NOTE]
> Multiline fields edit with the keyboard (clicking focuses the field without placing the caret), and `password` fields intentionally have no undo history. If the panel blurs while an unsubmitted form has unsaved edits, Heme preserves those values and restores the form on the next summon.

## Actions

An action has `id`, `title`, and optional `effects`. Action ids must be unique within their list.

- **Inline effects** (when `effects` is present): Heme runs them immediately with zero round-trip to your process.
- **Callback action** (when `effects` is omitted): Heme sends an `action` request back with `command`, `action`, and the selected `item`.

Keyboard bindings inside an extension view:

- <kbd>↵</kbd> runs the primary action (`actions[0]`).
- <kbd>⌘↵</kbd> runs the secondary action (`actions[1]`).
- <kbd>⌘K</kbd> opens the action menu listing every action for the current item or view.

## Effects

| Effect `type` | Fields | Behavior |
| --- | --- | --- |
| `open` | `target` | Opens a URL with a valid scheme, or an absolute / `~` path. Rejects `javascript:`, `data:`, empty targets, and control characters. |
| `reveal` | `path` | Reveals an absolute or `~` path in Finder. |
| `copy` | `text` | Copies `text` to the macOS pasteboard. |
| `toast` | `message`, `tone` | Shows a transient toast with tone `"info"`, `"success"`, or `"error"`. |
| `push` | `view` | Pushes a nested view onto the navigation stack (max depth **8**). |
| `pop` | none | Pops the top view off the navigation stack. |
| `close` | none | Dismisses the extension and closes the launcher. |
| `terminal` | `args`, optional `cwd` | Runs a program in the user's terminal app. `args` is a list of text that starts with the program; Heme does the quoting. `cwd` is an absolute or `~` folder. |
| `launch` | `app` | Opens an installed app by name, or the first one installed from a list of names. |

`terminal` and `launch` need Heme 0.3.5. Older versions reject a whole reply that contains them, so check [`heme.version`](/docs/lua-extensions/#the-heme-table) in Lua, or `heme_version` in `initialize`, first.

For an extension with [permissions](/docs/extensions/#permissions), `open` refuses apps, scripts, and other files that run. In a folder the extension can write to, it only opens plain folders and common documents, images, audio, and video. Use `reveal` for the rest.
