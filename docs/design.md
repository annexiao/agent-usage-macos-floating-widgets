# Design notes

[中文](design.zh-CN.md)

Short reasons for the choices a person might otherwise "fix".

## Both widgets

- **Desktop layer, not always on top.** The window sits one level above the desktop icons and below every app window, like the system widgets. It stays put when you click the wallpaper to reveal the desktop (`.stationary`).
- **163 pt square, 27 pt corners, white on translucent gray.** The size and look of a small macOS widget, so they sit beside system widgets without standing out. No shadow: on a borderless rounded window it draws a dark rim.
- **No close button.** Right-click for Open at Login and Quit.
- **Position is saved by hand** (top-left point), and restored only if that point is on a connected screen. AppKit's autosave can move the window to another monitor when the menu bar or Dock area changes.
- **Hidden command-line hooks** (`--print`, `--apply`, `--login-item`, `*_SNAPSHOT=<png>`) exist so an agent that cannot click can still build, check and screenshot the widgets.

## Usage

- **Shows what is used, not what is left.** The bar fills from the left as you use the week, and the number is the used percentage. It is meant to track progress toward 100%, so it never changes color or warns as it fills.
- **Reset as a countdown** (`resets 2d 16h 59m`), because "how long until it resets" is the question, not the calendar date.
- **Logos, not names.** Each bar uses the product's own monochrome menu-bar icon, read from the installed Claude and ChatGPT apps and tinted white. The app ships no logo files; without those apps (or if an update renames the icon) the bar shows the name "Claude" or "Codex" instead.
- **Reads local files only.** Once a session has made a request, Claude Code hands its status line the 7-day window (subscription logins only); the hook saves it. Codex writes its rate limits into its own session logs. No network, no API key, no login.
- **"ago" is when a session last confirmed the number.** The hook saves a reading only when its session just got a reply or its number changed, whether usage went up or down, so the age keeps moving while you work. An idle session re-rendering an old number is ignored.
- **Hourly refresh with quiet hours, plus a ↻ button.** The numbers only change when you use the tools, so frequent polling adds nothing.
- **Status line installer wraps instead of replacing.** It saves your existing status line setting and runs its command after the hook (through `sh -c`, with the same JSON input), so what you had keeps showing. `--uninstall` puts the setting back.

## Audio Switcher

- **Icons only, two columns: output on the left, microphone on the right.** A row like "AirPods sound + MacBook mic" is visible at a glance, so it needs no text.
- **The row in use is highlighted without relying on focus.** macOS's default-button style only shows in the active window, so the widget draws its own highlight.
- **A small icon beside a row opens a note** only for what the icons cannot show (for example "press the power button, it sleeps").
- **Bluetooth devices are connected first** with `blueutil` when macOS does not list them as sound devices yet, with a hint if they still do not appear.
- **The header line carries short status** ("Switching…", "✓") so the square stays the same size; only an error, or an opened note, adds a line below the rows.
