---
title: Clipboard History
order: 4
chapter: "04"
group: "guide"
summary: Turn on clipboard history, paste earlier copies, and see exactly what Heme stores, skips, and deletes.
prev_path: /docs/configuration/
prev_title: Configuration
next_path: /docs/built-in-extensions/
next_title: Built-in Extensions
---

Clipboard History keeps the text, links, images, and files you copy, so you can paste them again later. It is **off until you turn it on**, and Heme does not read your clipboard before then.

> [!WARNING]
> Copied items are stored on your Mac without encryption. Anyone who can read your account's files can read them.

## Turn It On

1. Type `clip`, or search for **Clipboard History**.
2. Press <kbd>↵</kbd> on **Turn On Clipboard History**.
3. If macOS asks whether Heme may paste from other apps, allow it. To stop being asked, set Heme to allow under **System Settings → Privacy & Security → Paste from Other Apps**.

Turning it off stops recording but keeps what is stored. **Clear History** deletes it. Both are in the <kbd>⌘K</kbd> menu.

## Use an Item

| Shortcut | Action |
| --- | --- |
| `↵` | Paste into the app you were using |
| `⌘↵` | Copy without pasting |
| `⌘K` | Pin, delete, open a link, show a file in Finder, clear the history, or turn it off |

Pasting needs permission under **System Settings → Privacy & Security → Accessibility**. Without it, <kbd>↵</kbd> copies the item and you paste it yourself.

Type to search. Search covers the first 4 KiB of each text and the full paths of copied files. Pinned items stay at the top.

## What Is Skipped

- Items that password managers mark as private.
- Copies made while another app has secure keyboard entry on. Some terminals have a setting that keeps it on all the time, and the page tells you when it is on.
- Copies made in apps you list in `clipboard_ignored_apps`.
- Text over 1 MiB and images over 20 MiB.

When a copy holds both text and a picture of it, as spreadsheet cells do, Heme keeps the text.

## Limits

Heme keeps 500 items for up to 30 days. Pinned items do not count towards the limit and never expire. Change the limits in [`config.toml`](/docs/configuration/):

```toml
clipboard_max_items = 500
clipboard_max_days = 30
clipboard_ignored_apps = ["com.example.bank"]
```

## Where It Is Stored

Items are in `~/Library/Application Support/heme/clipboard/`, which only your account can open. Heme asks Time Machine to leave the folder out of backups. Deleting an item, clearing the history, or reaching a limit removes the files too.
