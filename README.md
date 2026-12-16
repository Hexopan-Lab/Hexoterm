<p align="center"><img src="docs/images/icon.png" width="128" alt="Hexoterm icon"></p>

# Hexoterm

A fast, minimal macOS terminal for running many coding agents at once. Twenty projects, thirty Claude Code, Codex, Gemini or Kimi sessions, one window, and a sidebar that tells you which of them are working, sleeping, or waiting for you.

Black glass by default: a plain black terminal you can make see-through and blurred, like iTerm2.

![Hexoterm: projects and agents in the sidebar, split terminals on the right](docs/images/terminal.png)

## Features

- **Agent monitor.** The sidebar lists every agent (Claude Code, Codex, Gemini, Kimi, agy, aider, opencode, …) with how many are *running*, *sleeping*, *waiting for you* or *stopped*, plus a one-line note on what each is doing, taken from its terminal title. Click one to jump to it.
- **Projects in a sidebar.** Each project is a folder with its own tabs and splits, with a dot and a count showing what its agents are doing.
- **Tabs and splits.** `⌘T` new tab, `⌘D` split right, `⇧⌘D` split down, draggable dividers, zoom a pane, move between panes with the keyboard.
- **Needs-you alerts.** When an agent stops while you are looking elsewhere, its pane is flagged, the Dock icon gets a badge, and `⌘J` takes you to it.
- **Go to anything.** `⌘P` opens a switcher over every project and agent, with the ones that need you first.
- **Glass window.** Transparency and Blur sliders in Settings, like iTerm2.
- **Six themes.** Black (default), Midnight, Mocha, Dracula, Nord, Gruvbox.
- **Restores your layout.** Projects, tabs, splits and working directories come back on launch. Shells start only when you open a tab, so launch stays fast with dozens of projects. Agents are not restarted automatically.
- **System load at a glance.** CPU, memory and network at the bottom of the sidebar.
- **Sharp text.** GPU (Metal) rendering with thin strokes. On first launch it adopts the font of your iTerm2 default profile; otherwise it uses the bundled JetBrains Mono Nerd Font.

## A closer look

<table>
<tr>
<td width="34%" valign="top"><b>Agent monitor</b><br>Every agent in every project: running, sleeping, needs you or stopped, with a one-line note on what each is doing.<br><br><img src="docs/images/agent-monitor.png" alt="Agent monitor in the sidebar"></td>
<td valign="top"><b>Themes</b><br>Black by default, plus Midnight, Mocha, Dracula, Nord and Gruvbox.<br><br><img src="docs/images/theme-dracula.png" alt="Dracula theme"><br><br><b>Settings</b><br>Transparency and Blur sliders like iTerm2.<br><br><img src="docs/images/settings.png" width="520" alt="Settings window"></td>
</tr>
</table>

## Install

**Download.** Grab a `.dmg` from the [Releases](https://github.com/Hexopan-Lab/Hexoterm/releases) page: `arm64` for Apple silicon, `x86_64` for Intel Macs, or `universal` for both. Drag Hexoterm to Applications. The app is not notarized yet, so the first time, right-click it and choose Open.

**Build it yourself.**

Requires macOS 14 or later on Apple silicon, and Swift 6.2+ (Xcode or the Command Line Tools).

```sh
git clone https://github.com/Hexopan-Lab/Hexoterm.git
cd Hexoterm
scripts/build-app.sh      # creates dist/Hexoterm.app
open dist/Hexoterm.app
```

The app is ad-hoc signed, so on first launch macOS may ask you to confirm it (right-click → Open). Set `SIGN_IDENTITY` to sign with your own Developer ID. Use `ARCHS="x86_64"` (or `"arm64 x86_64"` for a universal app) to pick CPU types, and `scripts/make-dmg.sh` to pack a `.dmg`. `swift run Hexoterm` also works for development.

Pushing a tag such as `v2.0.0` runs the GitHub Actions workflow that builds and publishes all three DMGs.

## Shortcuts

| Action | Keys |
| --- | --- |
| New project (pick a folder) | `⌘N` |
| New tab | `⌘T` |
| Split right / down | `⌘D` / `⇧⌘D` |
| Close pane / tab | `⌘W` / `⇧⌘W` |
| Next tab | `⇧⇥` (Shift+Tab) or `⌃⇥` |
| Previous tab | `⌃⇧⇥` |
| Project 1–9 | `⌘1`–`⌘9` |
| Previous / next project | `⇧⌘↑` / `⇧⌘↓` |
| Pane left / right / up / down | `⌥⌘` + arrow |
| Previous / next pane | `⌘[` / `⌘]` |
| Zoom pane | `⇧⌘↩` |
| Go to project or agent | `⌘P` |
| Next agent that needs you | `⌘J` |
| Toggle sidebar | `⌘B` |
| Find, clear buffer | `⌘F`, `⌘K` |
| Text size | `⌘+`, `⌘-`, `⌘0` |
| Full screen | `⌘↩` |
| Settings | `⌘,` |

You can also drop a folder on the sidebar to add it. Right-click a project or tab to rename, reorder or remove it.

**Shift+Tab and agents.** Claude Code uses Shift+Tab to change mode, so Hexoterm only takes it when the project has more than one tab. Turn it off in Settings to always pass it to the agent; `⌃Tab` keeps switching tabs.

## Settings (`⌘,`)

- **Theme**, **Transparency** and **Blur**.
- **Font**, size and thin strokes.
- **Use Option as Meta key** (on by default; turn it off to type characters that need Option).
- **Shift+Tab switches to the next tab.**
- **Show CPU, memory and network in the sidebar.**

State is stored in `~/Library/Application Support/Hexoterm/state.json`.

## How agent status works

Twice a second each pane is sampled, without touching the output path:

1. The foreground process of the pane's pty is looked up; its arguments decide whether it is a known agent.
2. An agent that keeps producing output (its spinner) for 1.5 s is **running**. Output that only echoes your typing does not count.
3. When a running agent goes quiet for 2 s it is **sleeping** if you were looking at it, or **needs you** if you were not. A bell from an agent you are not looking at flags it too.
4. An agent that quits leaves its row marked **stopped**.

Only panes that have a shell running are counted, so tabs you have not opened since launch do not show up yet.

## Notes

- The background blur uses the same private macOS call as iTerm2 (`CGSSetWindowBackgroundBlurRadius`), looked up at run time. If a future macOS removes it, the window simply stays unblurred.
- Everything is local. Hexoterm makes no network requests and sends no telemetry.

## Development

```sh
scripts/test.sh                   # unit tests
swift scripts/make-icons.swift    # redraw the app icon
```

- `Sources/HexotermKit`: pure model code with tests (split tree, status tracker, saved state, fuzzy matching).
- `Sources/Hexoterm`: the AppKit app. `WorkspaceStore` owns projects, tabs and panes; `MainWindowController` lays out the sidebar, tab bar and the active tab's `SplitContainerView`; `TerminalPane` wraps a [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) view.

For layout debugging, `HEXOTERM_SNAPSHOT=/tmp/out.png HEXOTERM_STATE_DIR=/tmp/state .build/debug/Hexoterm` renders the window to a PNG and quits.

## Sponsor

If Hexoterm is useful to you, you can [sponsor its development](https://github.com/sponsors/abedinia).

## License

MIT. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.
