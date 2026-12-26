<p align="center"><img src="docs/images/icon.png" width="128" alt="Hexoterm icon"></p>

# Hexoterm

A fast, minimal macOS terminal for running many coding agents at once. Twenty projects, thirty Claude Code, Codex, Gemini or Kimi sessions, one window, and a sidebar that tells you which of them are working, sleeping, or waiting for you.

Deep navy glass by default: a dark blue terminal you can make see-through and blurred, like iTerm2.

## Features

- **Agent monitor.** The sidebar lists every agent (Claude Code, Codex, Gemini, Kimi, agy, aider, opencode, …) with how many are *running*, *sleeping*, *waiting for you* or *stopped*, plus a one-line note on what each is doing or what it is waiting for, such as a permission. Click one to jump to it.
- **Overview (`⌘O`).** One screen for everything: CPU, GPU, memory and network graphs, how much of each agent's plan is used, and a card per agent with its project, git branch, state, how long it has been in it, CPU and memory. Arrow keys and Return jump to one.
- **Limits.** How much of your Claude Code, Codex and agy plans is used and when they reset, always visible in the sidebar.
- **Start an agent in one click.** Buttons at the top right, or `⌥⌘1`–`⌥⌘3`, open a new tab with claude, codex or agy already running.
- **Projects in a sidebar.** Each project is a folder with its own tabs and splits, with a dot and a count showing what its agents are doing.
- **A color and icon per project.** Every project gets its own, picked to be different from the others and to suit its name, and you can change it: 10 colors, 32 icons. The sidebar, tabs, the frame of the active pane, the overview and `⌘P` all use it, so you always know where you are.
- **Your order.** Drag a project up or down in the sidebar; `⌘1`–`⌘9` follow the list.
- **Instant switching.** `⌘1`–`⌘9` go to a project, `⌘L` back to the last one, and `⇧⌘J` walks through the agents of the project you are in.
- **Tabs and splits.** `⌘T` new tab, `⌘D` split right, `⇧⌘D` split down, draggable dividers, zoom a pane, move between panes with the keyboard.
- **Needs-you alerts.** When an agent stops while you are looking elsewhere, its pane is flagged, the Dock icon gets a badge, and `⌘J` takes you to it.
- **Pictures in the conversation.** Click `[Image #1]` in Claude Code to see the picture in Quick Look, without leaving the terminal. Paste a screenshot or a copied file with `⌘V`, or drop one on a terminal, and the agent gets it. Programs can also draw pictures between the text (Kitty graphics, iTerm2 images and Sixel).
- **Go to anything.** `⌘P` opens a switcher over every project and agent, with the ones that need you first.
- **Glass window.** Transparency and Blur sliders in Settings, like iTerm2.
- **Eighteen themes.** Dark: Hexo Blue (default), Black, Hologram, Midnight, Mocha, Dracula, Nord, Gruvbox, Ember, Evergreen, Abyss, Aubergine, and Signal for the most contrast. Muted: Graphite, Fjord, Rosewood. Light: Daylight, Paper.
- **Activity line.** A thin line glides along the top of a terminal while something runs in it.
- **Fifteen app icons.** Pick one in Settings; the Dock keeps it after you quit.
- **Restores your layout.** Projects, tabs, splits and working directories come back on launch. Shells start only when you open a tab, so launch stays fast with dozens of projects. The project you were in always opens with a terminal, and without any projects you get one in your home folder. Turn on "Continue agents when their tab is reopened" in Settings to pick conversations back up as well.
- **System load at a glance.** CPU, GPU, memory and network at the bottom of the sidebar, plus CPU and memory per agent, counting every tool and server it started.
- **Light on memory.** Terminals you are not looking at give back their GPU buffers.
- **Sharp text.** GPU (Metal) rendering with thin strokes. On first launch it adopts the font of your iTerm2 default profile; otherwise it uses the bundled JetBrains Mono Nerd Font.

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
| Last project, and back again | `⌘L` |
| Next agent in this project | `⇧⌘J` |
| Pane left / right / up / down | `⌥⌘` + arrow |
| Previous / next pane | `⌘[` / `⌘]` |
| Zoom pane | `⇧⌘↩` |
| Go to project or agent | `⌘P` |
| Next agent that needs you | `⌘J` |
| Overview | `⌘O` |
| New tab with claude / codex / agy | `⌥⌘1` / `⌥⌘2` / `⌥⌘3` (the ones you have installed) |
| Toggle sidebar | `⌘B` |
| Find, clear buffer | `⌘F`, `⌘K` |
| Text size | `⌘+`, `⌘-`, `⌘0` |
| Full screen | `⌘↩` |
| Settings | `⌘,` |

You can also drop a folder on the sidebar to add it. Right-click a project or tab to rename, reorder or remove it. To change the color and icon of a project, right-click it and choose **Color and Icon…**, or click its mark at the start of the tab bar; the arrow keys work there too. To remove several projects at once, click **Select** above the list, tick them and click **Remove**; nothing on disk is deleted.

**Shift+Tab and agents.** Claude Code uses Shift+Tab to change mode, so Hexoterm only takes it when the project has more than one tab. Turn it off in Settings to always pass it to the agent; `⌃Tab` keeps switching tabs.

## Settings (`⌘,`)

- **Theme**, **App icon**, **Transparency**, **Blur** and the **Activity line**.
- **Font**, size and thin strokes.
- **Use Option as Meta key** (on by default; turn it off to type characters that need Option).
- **Shift+Tab switches to the next tab.**
- **System load** in the sidebar: CPU, GPU, memory and network.
- **Plan limits**: how much of each agent's plan is used.
- **Continue agents when their tab is reopened** (off by default): runs `claude --continue`, `codex resume --last` or `agy --continue`.

State is stored in `~/Library/Application Support/Hexoterm/state.json`.

## How agent status works

Twice a second each pane is sampled, without touching the output path:

1. The foreground process of the pane's pty is looked up; its arguments decide whether it is a known agent.
2. An agent that reports its own state is believed. Claude Code, Codex, agy and opencode do this through the [Program Status Protocol](https://docs.otty.sh/vt/osc/osc-7501) (OSC 7501), with nothing to set up. One that is blocked on a permission, a question or a sign-in **needs you** until you answer, even while you are looking at it, and its row says why. Reports count only while an agent is in the foreground, and go away with it.
3. Without reports, Hexoterm goes by the output. An agent that keeps producing output (its spinner) for 1.5 s is **running**. Output that only echoes your typing does not count.
4. When a running agent goes quiet for 2 s it is **sleeping** if you were looking at it, or **needs you** if you were not. A bell from an agent you are not looking at flags it too.
5. An agent that reports a failure shows **error** in red until it moves on.
6. An agent that quits leaves its row marked **stopped**.

Only panes that have a shell running are counted, so tabs you have not opened since launch do not show up yet.

## Notes

- Light themes stay at least 88% solid whatever the Transparency setting, because dark text over a dark desktop is hard to read. Programs that ask for the background color get the real one, so Claude Code matches light and dark themes if you choose **Auto** with its `/theme` command.
- The background blur uses the same private macOS call as iTerm2 (`CGSSetWindowBackgroundBlurRadius`), looked up at run time. If a future macOS removes it, the window simply stays unblurred.
- Hexoterm sends no telemetry and never reads your sign-in tokens. Claude Code's limits come from the numbers it caches in `~/.claude.json`, so they are as fresh as Claude Code's last check. For the others Hexoterm runs `codex app-server` and `agy usage --json` every 5 minutes, and those tools contact their own services. Turn limits off in Settings to stop that.
- Terminals start with `FORCE_HYPERLINK=1` and `CLAUDE_CODE_FORCE_TERMINAL_IMAGES=1`, because Claude Code turns links and pictures on only for terminals it knows by name. Values you set yourself win.
- GPU load is for the whole Mac; macOS does not report it per terminal.
- An app icon other than the default is stored as a custom icon on the app itself, the way Finder does it. `codesign --verify --strict` then complains about Finder information on the bundle; choosing the default icon removes it.

## Development

```sh
scripts/test.sh                   # unit tests
swift scripts/make-icons.swift    # redraw the app icons
```

- `Sources/HexotermKit`: pure model code with tests (split tree, status tracker, saved state, themes, project colors and icons, switching, links to files, plan limits, process tree, fuzzy matching).
- `Sources/Hexoterm`: the AppKit app. `WorkspaceStore` owns projects, tabs and panes; `MainWindowController` lays out the sidebar, tab bar and the active tab's `SplitContainerView`; `TerminalPane` wraps a [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) view.

For layout debugging, `HEXOTERM_SNAPSHOT=/tmp/out.png HEXOTERM_STATE_DIR=/tmp/state .build/debug/Hexoterm` renders the window to a PNG and quits.

## Sponsor

If Hexoterm is useful to you, you can [sponsor its development](https://github.com/sponsors/abedinia).

## License

MIT. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.
