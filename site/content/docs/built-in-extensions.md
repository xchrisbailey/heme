---
title: Built-in Extensions
order: 5
chapter: "05"
group: "guide"
summary: The nine extensions that ship with Heme, the commands they add, and the permissions they need.
prev_path: /docs/clipboard-history/
prev_title: Clipboard History
next_path: /docs/extensions/
next_title: Extensions Overview
---

Nine extensions ship inside Heme. They are off until you turn them on: press <kbd>⌘,</kbd> to open Settings, then choose **Extensions**, where they are marked **Built in**. Each one starts when you first use it and stops again when idle.

The **Extension Store** (`store`) is also built in, and on from the start. It installs and updates the [community extensions](/extensions/).

Search for a command by name, or type its keyword and a space to open it.

## Commands

| Extension | Command | Keyword |
| --- | --- | --- |
| **Apple Music** | Apple Music | `music` |
| | Play or Pause Music, Next Track, Previous Track, Favorite Current Track | |
| **Atuin** | Search Shell History | `atuin` |
| | Failed Commands | |
| **GitHub** | My Pull Requests | `prs` |
| | Review Requests | `reviews` |
| | My GitHub Issues | `issues` |
| | GitHub Notifications | |
| | Search GitHub Repositories | `gh` |
| **Google Chrome** | Search Chrome Tabs | `tabs` |
| | Search Chrome History | `history` |
| | Search Chrome Bookmarks | `bookmarks` |
| | New Incognito Window | |
| **Homebrew** | Search Homebrew | `brew` |
| | Installed Homebrew Packages, Homebrew Upgrades | |
| **Kill Process** | Kill Process | `kill` |
| | Open Ports | `ports` |
| **Obsidian** | Search Obsidian Notes | `notes` |
| | Search Inside Obsidian Notes, New Obsidian Note, Open Daily Note | |
| **System** | Eject Disks | `eject` |
| | Lock Screen, Sleep, Turn Off Displays, Toggle Dark Mode, Empty Trash | |
| **Visual Studio Code** | Open Recent in VS Code | `code` |
| | Open Recent in Cursor | `cursor` |

## Permissions & Requirements

| Extension | Needs |
| --- | --- |
| Apple Music | Permission to control Music |
| Atuin | [Atuin](https://atuin.sh) |
| GitHub | The [GitHub CLI](https://cli.github.com), signed in with `gh auth login` |
| Google Chrome | Tabs: permission to control Chrome. History and bookmarks: Full Disk Access for Heme |
| Homebrew | [Homebrew](https://brew.sh) |
| Obsidian | Obsidian. macOS may ask before Heme can read vaults in Documents or iCloud Drive |
| System | Dark mode: permission to control System Events. Trash: permission to control Finder |
| Visual Studio Code | VS Code or Cursor |

macOS asks for permission to control another app the first time a command needs it.

> [!WARNING]
> Full Disk Access applies to Heme and to every extension you turn on. Leave it off if you only want to search Chrome's tabs.

## Good to Know

- **Apple Music** searches and plays your own library and playlists. The Apple Music catalog is not available to scripts. Opening the list never starts Music, but Play or Pause does.
- **Atuin** never changes your history or runs a command; <kbd>↵</kbd> copies it. Passwords typed into past commands show up in search, just as they do in Atuin. Commands run by coding agents are hidden unless you set `show_agents = true`.
- **GitHub** keeps lists for a minute. Choose Refresh in the <kbd>⌘K</kbd> menu to load them again.
- **Google Chrome** can take a moment to save your newest visits, so they may be missing from history at first.
- **Homebrew** installs, upgrades, and removes packages in a Terminal window, so you can follow along and type a password.
- **Kill Process** quits an app without offering to save open documents. Force Quit ends it at once. Processes owned by the system or another user cannot be stopped.
- **Open Ports** shows ports that your own programs listen on.
- **Obsidian** note search matches names and folders and shows the 200 most recently changed matches. Open Daily Note needs Obsidian's Daily notes plugin.
- **System** asks before emptying the Trash. Locking the screen uses a macOS call that Apple does not document, so a future macOS version could break it.

Atuin reads its settings from [`config.toml`](/docs/configuration/):

```toml
[extensions.atuin]
show_agents = true
terminal = "Terminal"
```

## Change a Built-in Extension

Copy its folder from `Heme.app/Contents/Resources/extensions/` into `~/.config/heme/extensions/`, then turn the copy on in Settings. Your folder replaces the built-in extension with the same id. This works for the ones written in Lua. Google Chrome, Homebrew, and Kill Process are compiled into Heme.

To write your own, start with the [Extensions Overview](/docs/extensions/).
