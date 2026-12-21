---
name: macos-floating-widget
description: >
  Build, fix, or ship a small native macOS utility window in Swift/AppKit, especially an
  always-on-top floating widget (desktop-widget look, translucent, rounded) or a small app
  installed to /Applications and opened at login. Covers the AppKit traps that look fine in a
  quick test and break in daily use, plus how to verify UI when you cannot click.
  Triggers: 浮窗 / 小窗口 / 小 app / widget / always on top / 开机启动 / login item / NSPanel / AppKit.
---

# macOS floating widget (Swift / AppKit)

Worked examples in this repo: `audio-switcher/` (two files, swiftc) and `usage/app` (SwiftPM).
Every item below cost a real round trip before it was found.

## 1. Window recipe

```swift
let w = NSPanel(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
w.isOpaque = false; w.backgroundColor = .clear; w.hasShadow = false   // shadow draws a dark rim
w.level = .floating                    // or desktop layer, see below
w.hidesOnDeactivate = false            // NSPanel default is true: it vanishes when the app deactivates
w.isMovableByWindowBackground = true
w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
```

- **Ask which layer it lives on.** "Always on top" = `.floating`. "Like a desktop widget, under
  every window" = `NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)`:
  one above Finder's desktop-icon window (at the icon level itself Finder takes the clicks), below
  normal windows (0). Always-on-top often turns into "desktop layer" after a day of real use.
- **`.stationary` is required.** Without it, macOS "click wallpaper to reveal desktop" sweeps the
  widget away with normal windows and a second click brings it back; the system widgets stay put.
- **No close button** on a borderless panel: give it a right-click menu with Quit (and "Open at Login").
- `.nonactivatingPanel`: clicks work without stealing focus from what the user is typing in.

## 2. Look

- **Rounded translucency needs `NSVisualEffectView.maskImage`.** `layer.cornerRadius` does not cut a
  `.behindWindow` blur, so square light edges show outside the corners. Use a stretchable rounded-rect
  image (`capInsets` = radius, `resizingMode = .stretch`) and call `window.invalidateShadow()` after
  every resize.
- **`hasShadow = false`.** On a borderless rounded window the system shadow draws a dark 1 pt rim
  around the shape; the system widgets have none.
- **Match the system widgets:** a small desktop widget measured 163 × 163 pt, corner ≈ 27 pt
  (from a screenshot: widget height in px ÷ the known pt height of our own window in the same shot).
- **A fixed square cannot grow lines.** Put short transient status ("Switching…", "✓", a warning) in
  the header line with a priority order; only rare long content (errors, an opened note) may grow it.
- Counterintuitive notes go behind a small icon at the end of the row that expands inline. An `NSPopover` from a small borderless
  panel rendered clipped and empty; inline expansion was simpler and reliable.

## 3. State that must stay visible

- **Never show "current selection" with the default-button style (`keyEquivalent = "\r"`).** macOS
  only draws it in the key window, so the highlight disappears the moment focus moves elsewhere.
  Draw the selected state yourself (layer background + attributed title).
- **`NSButton.title` read after setting `attributedTitle` returns the attributed string's text.**
  Restyling from `title` with padding adds the padding again on every refresh; on a 1 s timer the
  labels drift out of view within seconds. Keep the label in a separate property.

## 4. Verifying without clicks

An agent often cannot send clicks (no Accessibility or System Events permission). So build verification in:

- Hidden CLI hooks: `App --apply <preset>` (run the action, print ok/error, exit) and an env var
  that renders the window to a PNG and quits (`AUDIO_SNAPSHOT=<png>`, plus variants for each state).
- **Let timers run several cycles before capturing.** The drifting-label bug passed a 1-refresh
  snapshot and failed after 4 s. Prove the snapshot can fail by building the old code once.
- **A window-only capture (`screencapture -l <id> -o`) cannot show behind-window artifacts** (the
  square-corner bug read as fully transparent in both versions). Capture the screen region instead:
  get bounds with `CGWindowListCopyWindowInfo` (filter by pid; layer 3 = floating), then
  `screencapture -x -R x,y,w,h` in those global coordinates. Capture before and after the fix.
- Clicking, dragging, reveal-desktop, and login at boot remain the user's to test: say so with steps.

## 5. Packaging and install

- **Say whose app it is before the first install:** `NSHumanReadableCopyright` names where its source
  lives (Finder's Get Info shows it), the display name says what it does, the bundle id uses the
  owner's own prefix, and the project's spare copy sits in `build/app.noindex/` so Spotlight lists one
  app. Without that, a later cleanup (by a person or an agent) can delete it as unknown third-party software.

The two `install.sh` scripts in this repo are the working version of these steps: stage the bundle in a
fresh temp folder (a copy on the Desktop picked up extended attributes and codesign failed), `xattr -cr` and ad-hoc `codesign`, quit the running copy, then replace the installed app
rather than copying into it (copying into an existing bundle keeps stale files): move the old one to
the Trash, `ditto` the new one in, and move the old one back if that fails.

- **Open at Login:** `SMAppService.mainApp.register()` (macOS 13+, `import ServiceManagement`).
  Install to `/Applications` first; the registration points at the bundle URL. Expose it as
  `App --login-item on|off|status` and a right-click toggle. Verify with `sfltool dumpbtm`
  (entry shows `[enabled, allowed]` and the `/Applications` URL).
- **Save the position yourself; do not use `setFrameAutosaveName`.** AppKit's autosave also stores the
  screen's visible frame; when that stops matching (menu bar / Dock area changes) it moves the window
  to the current main screen, so with several monitors the widget reopened on the wrong one. Store the
  top-left point in `windowDidMove`, restore it with `setFrameTopLeftPoint` only if the point is on a
  connected screen, else fall back to a default corner. Verify: launch, read bounds, quit, relaunch twice.
- Removing an old copy of an app: move it to `~/.Trash`, do not `rm -rf` (reversible; some agent harnesses refuse rm -rf).
