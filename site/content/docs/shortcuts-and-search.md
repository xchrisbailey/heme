---
title: Shortcuts & Search
order: 2
chapter: "02"
group: "guide"
summary: Every default keyboard shortcut, the calculator, how fuzzy + frecency ranking works, indexed folders, and live directory watching.
prev_path: /docs/getting-started/
prev_title: Getting Started
next_path: /docs/configuration/
next_title: Configuration
---

## Default Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌥ Space` | Summon / dismiss Heme (configurable) |
| `↓` / `Ctrl+N` / `Tab` | Next result |
| `↑` / `Ctrl+P` / `Shift+Tab` | Previous result |
| `↵` | Launch or focus selected app, open a command, copy a calculator answer, or run an item's first action |
| `⌘↵` | Reveal selected app in Finder, run an item's second action, or submit a form |
| `⌘K` | Show the actions of the selected item or page |
| `⌘R` | Retry a failed extension request, or reload an extension that changed |
| `⌘1`–`⌘9` | Launch visible result #1–#9 immediately |
| `Esc` | Cancel hotkey recording → exit Settings → clear query → back one extension view → dismiss & restore focus |
| `⌘U` | Download an available update, or restart to install it |
| `⌘,` | Toggle inline Settings view |
| `⌘Q` | Quit Heme |

## Calculator & Unit Conversion

Type a sum or a conversion into search. The answer is the first row, and <kbd>↵</kbd> copies it as a plain number. Everything is worked out on your Mac.

| Type | Answer |
| --- | --- |
| `(2+3)*4` | `20` |
| `20% of 50` | `10` |
| `200 + 10%` | `220` |
| `2^10` | `1,024` |
| `sqrt(16)` | `4` |
| `5 km to mi` | `3.106856 mi` |
| `72f to c` | `22.22222 °C` |
| `1 GB in MB` | `1,000 MB` |

- **Functions:** `sqrt`, `cbrt`, `abs`, `round`, `floor`, `ceil`, `sin`, `cos`, `tan`, `ln`, `log` (base 10), and `exp`, plus `pi`, `tau`, `e`, and `mod`.
- **Units:** length, mass, volume, area, time, speed, data, and temperature. Cups, pints, quarts, and gallons are US sizes.
- Currency is not supported, because rates need the network.

## Fuzzy & Acronym Ranking

Typing any query runs Heme's warm, zero-allocation-per-candidate ranker backed by Blood's `pkg/fuzzy`. On a 250-app catalog, `blood bench` measures median ranking latency at **~1 µs** across prefix, acronym, and empty queries:

- **Prefix matches** (`saf` → Safari, `find` → Finder) jump straight to the top.
- **Acronym matches** (`vsc` → Visual Studio Code, `am` → Activity Monitor) work out of the box.
- **Alternate names** (such as `Code` for Visual Studio Code) are indexed alongside display names.
- **Empty query** shows your top frecency apps immediately, with a subtle indicator dot for apps already running.

Heme launches and focuses apps directly via `NSWorkspace` and `NSRunningApplication` — no `/usr/bin/open` fork/exec overhead.

## Frecency Scoring

Every time you launch an app through Heme, it increments `launch_count` and records `last_launch_epoch_s` in `~/Library/Application Support/heme/frecency.json`. Unlaunched apps score `0`; launched apps combine a recency bucket weight with a smooth logarithmic launch bonus:

$$
\text{score} = \left\lfloor \frac{\text{recency\_weight} \times \lfloor 100 \cdot \ln(1 + \text{launches}) \rfloor}{1000} \right\rfloor
$$

Recency buckets (`recency_weight`):

| Time since last launch | Weight |
| --- | --- |
| ≤ 1 hour (`3,600 s`) | `400` |
| ≤ 24 hours (`86,400 s`) | `200` |
| ≤ 7 days (`604,800 s`) | `120` |
| ≤ 30 days (`2,592,000 s`) | `70` |
| > 30 days | `35` |

Because the count term uses $\ln(1 + n)$, an app you launched yesterday dozens of times stays ahead of a one-off app without locking out newer habits forever.

## Indexed Directories

Heme scans these folders by default:

| Path | Max Depth | Label |
| --- | --- | --- |
| `/Applications` | `2` | `Applications` |
| `~/Applications` | `2` | `Applications` |
| `/System/Applications` | `2` | `System` |
| `/System/Library/CoreServices/Applications` | `1` | `System` |
| `/System/Cryptexes/App/System/Applications` | `1` | `System` |
| Each entry in `extra_dirs` | `2` | Folder basename |

Heme includes `LSUIElement` apps in search results while excluding Heme itself (`com.xchrisbailey.heme`).

## Live Watching & Metal Icon Atlas

An `FSEventStream` self-pipe watcher monitors every scan root so installing, updating, or removing an `.app` refreshes the index within about a second while idle CPU stays near zero.

App icons are rendered through Blood's GPU icon atlas (`IconKind.File` with startup `IconKind.Prewarm`), supporting both `.icns` and Asset Catalog icons. When an app bundle changes on disk, Heme calls `evict_icon` so updated icons reload cleanly without hitching.
