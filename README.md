# agent-usage-macos-floating-widgets

[中文](README.zh-CN.md)

Two small macOS desktop widgets, the size of a system widget, that sit on the desktop under your windows.

| Usage | Audio Switcher |
|---|---|
| ![Usage](docs/usage.png) | ![Audio Switcher](docs/audio-switcher.png) |
| How much of your 7-day Claude and Codex subscription you have used, and when it resets. | One click switches where sound goes and which microphone is used. Each row is one combination: output on the left, mic on the right. |

**Why.** Checking your weekly Claude Code and Codex usage means opening a session or a settings page, and
macOS needs several clicks (and sometimes a Bluetooth reconnect) to change both speaker and microphone.
These keep both one glance or one click away.

## Get it

This repo is written for your coding agent. Clone it somewhere you will keep (later changes and removal
run from it), open it in Claude Code, Codex or a similar agent and say:

> Read AGENT-SETUP.md and set these widgets up for me.

The agent asks which widgets you want, checks what those need on your Mac, asks you a few questions one at a
time in your language, writes the answers into the config files, then builds, installs and checks the widgets you chose.

**Needs:** macOS 14+ with Swift 5.10 or newer from the Xcode Command Line Tools (Audio Switcher alone also
builds on macOS 13), and, for the Claude bar, `jq` (built into macOS 15; Homebrew on 13/14). Usage needs a Claude
subscription plan (such as Pro or Max) and/or the Codex CLI; these are not offered in every region, so check yours. Audio Switcher needs no subscription, and uses [`blueutil`](https://github.com/toy/blueutil) from
Homebrew to connect Bluetooth devices (a Homebrew mirror works where downloads are slow). You can install either widget alone.
The widgets' labels and messages are in English.

## What setup changes on your Mac

- Adds `Usage.app` and/or `Audio Switcher.app` to `/Applications`, and, if you say yes, to Open at Login.
- For the Claude bar: points Claude Code's status line (`statusLine` in `~/.claude/settings.json`) at a
  small hook in `~/.claude/usage-widget/`. A status line you already had keeps running after it, and
  `settings.json` is backed up once as `settings.json.before-usage`. Claude Code works the same: the hook
  prints nothing of its own and added on average about 30 ms to each status line refresh on our test Mac.
  If you had no status line before, some footer hints (such as `? for shortcuts`) no longer show, because
  Claude Code hides them whenever a status line is set. If you later replace your status line (for example with `/statusline`), the Claude bar stops
  updating until you run `usage/scripts/install-statusline.sh` again.
- May install `jq` and `blueutil` with Homebrew.

To undo it, ask your agent to follow "Removing everything" in [AGENT-SETUP.md](AGENT-SETUP.md).

## Where things are

| Want to change | File |
|---|---|
| Sound devices and rows | `audio-switcher/Config.swift` |
| Bars shown, Claude account, quiet hours | `usage/app/Sources/Usage/Config.swift` |
| App identifiers | `audio-switcher/Info.plist`, `usage/Info.plist` |
| How Claude usage gets recorded | `usage/statusline/usage-statusline.sh`, installed by `usage/scripts/install-statusline.sh` |
| Why it looks and behaves this way | `docs/design.md` |
| AppKit traps for small floating windows | `skills/macos-floating-widget/SKILL.md` |

## Privacy

- **The widgets make no network requests** and need no API key. Usage reads local files only: the snapshot
  the status line hook writes (`~/.claude/usage-widget/usage-snapshot.json`), Codex's own session logs (`~/.codex/sessions`),
  and the menu-bar icons inside the Claude and ChatGPT apps.
- **The status line hook** reads your Claude account email from `~/.claude.json` and stores the part before
  `@` in that snapshot, so the widget can tell accounts apart. Next to it, it keeps one small file per Claude Code
  session (named by session id; it holds the session's total API time and last usage numbers) to tell a new reply
  from an old number.
- **Setup runs through your coding agent.** It reads your sound devices, Bluetooth addresses and Claude Code
  settings, and if your agent runs on a cloud service, that service sees what it reads.
- **Four files end up holding your details:** both `Config.swift` files (device names, Bluetooth addresses,
  maybe a Claude account name) and both `Info.plist` files (your id). Keep that copy local; do not push it
  to a public fork.

## Support

Not affiliated with Anthropic or OpenAI. Usage reads files that Claude Code and the Codex CLI write for
themselves, so an update to either can break a bar until this repo catches up.

Provided as is. Issues are welcome but may not get a reply. Please leave your own device names,
Bluetooth addresses and session logs out of any issue.

## License

MIT
