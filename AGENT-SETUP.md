# Agent setup: build these widgets for your user

You are a coding agent (Claude Code, Codex, or similar) and your user handed you this repo. Your job:
find out what they want, write it into the config files, then build, install and check the widgets
they chose. You run every command yourself; your user only answers questions. Run every command from
the repo root.

## Ground rules for the interview

1. **Speak your user's language.** If they write in Chinese, ask in Chinese; in English, ask in English.
   The widgets' own labels and messages are in English.
2. **Ask which widgets first, then look before you ask.** Read only what the chosen widgets need
   (Step 1), and ask only what the system cannot tell you.
3. **One question at a time.** Each question says why you ask and offers a default. "Default" or
   "you decide" means: use the default.
4. **Copy device names exactly** as macOS prints them. Never retype or "clean up" a name.
5. **Repeat the answers back** as a short summary and get a yes before you build.
6. **Do only what was chosen.** If your user wants one widget, skip every step for the other.
7. **Keep their edits local.** Four files end up holding their details: `audio-switcher/Config.swift`
   (device names, Bluetooth addresses), `usage/app/Sources/Usage/Config.swift` (maybe an account name),
   and the two `Info.plist` files (their id). Do not commit or push them.

## Step 0: which widgets

Ask: "Do you want both widgets, or only one? Usage shows how much of your weekly Claude / Codex
subscription you have used. Audio Switcher switches speakers and microphone in one click."
Default: both.

## Step 1: check the machine

Run the common lines, then only the block for each chosen widget. For Audio Switcher, first ask your
user to turn on and connect every device they want a row for: macOS lists only devices connected now.

```bash
# Both
sw_vers -productVersion        # macOS 14+ to build Usage (Swift 5.10); Audio Switcher alone: 13+
swift --version                # Swift 5.10 or newer. None: xcode-select --install
which jq                       # Claude bar and the device list below; ships with macOS 15+, on 13/14: brew install jq
which brew                     # Homebrew, for jq (macOS 13/14) and blueutil

# Usage
ls /Applications/Claude.app /Applications/ChatGPT.app      # bar logos; missing is fine, the bar shows a name
jq 'has("statusLine")' ~/.claude/settings.json              # Claude bar: true means they already have a status line
grep -rq '"rate_limits"' ~/.codex/sessions 2>/dev/null && echo found   # Codex bar: Codex has written usage limits

# Audio Switcher
ls /opt/homebrew/bin/blueutil /usr/local/bin/blueutil 2>/dev/null   # none: brew install blueutil (Bluetooth rows only)
# Sound devices: exact name, then what it can be (output = plays sound, input = a microphone)
system_profiler -json SPAudioDataType | jq -r '.SPAudioDataType[]._items[] | "\(._name)\t\(if .coreaudio_device_output then "output " else "" end)\(if .coreaudio_device_input then "input" else "" end)"'
system_profiler SPAudioDataType   # without jq: names end in ":"; "Output Channels" / "Input Channels" lines say which
system_profiler SPBluetoothDataType         # paired Bluetooth devices and their addresses
```

Do not print the contents of their status line setting: a custom command can hold a token.

No Swift: run `xcode-select --install` and wait for your user to finish the installer window. No
Homebrew but it is needed: ask your user to install it from brew.sh themselves (it asks for their
password), or skip what needs it (Bluetooth rows, the Claude bar on macOS 14).

The unit tests in Step 6 need XCTest, which comes with full Xcode; with the Command Line Tools only,
skip `swift test` and run the other checks.

What Usage needs to show a bar, so say it plainly if something is missing:

- **Claude bar:** a Claude subscription plan (such as Pro or Max), signed in to Claude Code. Claude Code passes
  the 7-day window to the status line only for subscription logins, and only once a session has made
  a request. A `~/.claude`
  folder alone does not mean there will be a reading.
- **Codex bar:** the Codex CLI, signed in with a ChatGPT plan, used at least once. The `grep` above
  is a first hint only (it also matches shorter limits); `Usage --print` after install is the real check.

Neither is there: Usage has nothing to show yet. Say so, and offer Audio Switcher alone.

## Step 2: Usage questions (skip if not wanted)

| # | Ask | Default | Goes to |
|---|---|---|---|
| U1 | Which bars: Claude, Codex, or both? (Skip the question if only one applies.) | the ones Step 1 found | `sources` in `usage/app/Sources/Usage/Config.swift` |
| U2 | (Claude bar only) Do you switch between several Claude accounts and want only one shown? If yes, which (the part of its email before @)? | no: `nil`, show whichever is signed in | `expectedClaudeAccount` |
| U3 | Hours with no automatic refresh, for example overnight? | 22:30 to 06:30 | `quietHours` (`QuietHours.none` for none) |

Claude data comes from Claude Code's status line. Codex data comes from the Codex CLI's local
session files, so the Codex bar updates after the user runs Codex. Neither reads the network or
needs an API key; ↻ re-reads these files and cannot fetch a newer number. Say this in one sentence
if they ask.

Limits to mention when they matter to your user:

- **U2 is a filter, not a second store.** There is one Claude snapshot, from the last session that
  got a reply. A session in another account replaces it, and the widget then shows "other account"
  until the chosen account gets a reply. Two accounts whose emails share the part before @ look
  the same.
- **Codex has no account choice.** It shows the newest weekly reading in the 20 most recently changed
  session files (the last 1 MB of each), whichever account wrote it.

## Step 3: Audio Switcher questions (skip if not wanted)

Show the device list from Step 1, then:

| # | Ask | Default |
|---|---|---|
| A1 | Which combinations do you switch between? Each one is a row: where sound goes, and which microphone. Up to four rows fit the widget. | up to four rows: each output device, with its own mic if it has one, else the built-in mic |
| A2 | For each Bluetooth device in a row: is it the one with address X? (from `SPBluetoothDataType`) | the matching paired device |
| A3 | Icon for each device: headset, AirPods, speaker, or Mac? | guess from the name, confirm |
| A4 | Anything surprising about a device you want a note for (for example "press the power button, it sleeps")? | none |

Before you write the file, check each row against the device list: its output must appear as an
output, its mic as an input. A Mac without a built-in microphone (Mac mini, Mac Studio, Mac Pro)
needs another mic for every row. Two devices with the same name cannot be told apart: tell your
user and let them rename one in Audio MIDI Setup. A Bluetooth device that is paired but switched
off is not in the list; you can add it from `SPBluetoothDataType` and the widget connects it when
clicked, but you cannot check what it can be until it is connected: ask your user to connect it once
and run the device list again.

Write the answers into `audio-switcher/Config.swift`: one `Device` per device (name copied exactly,
a short `label`, an `icon`, and for Bluetooth devices `bluetooth` with its address and a `hint` that
says what to do when it does not appear), one `Preset` per row. A row's note (A4) goes in `oddity`;
`oddityIcon` is any SF Symbol name (default `info.circle`). Replace all
four example rows and both placeholder addresses: the installer stops while `aa-bb-cc-dd-ee-01` or
`-02` is still in the file. Names can contain Chinese characters and curly apostrophes (’); keep them
as printed, and escape only `"` and `\` inside the Swift string.

## Step 4: owner details

| Ask | Default | Goes to |
|---|---|---|
| A short id for app identifiers, usually your name in lowercase (letters and dashes only) | macOS user name, with any other character turned into `-` | in the `Info.plist` of each chosen widget (`audio-switcher/`, `usage/`), replace `example` in `com.example.…`: `com.example.usage` becomes `com.alex.usage` |

The install scripts fill in where the source lives (shown in Finder's Get Info), so a later cleanup
can tell these apps are the user's own.

## Step 5: confirm, build, install

Show the summary, get a yes, then run in this order, and stop at the first one that fails (the apps
are built before Claude's settings are touched):

```bash
bash audio-switcher/install.sh               # only if Audio Switcher is wanted
bash usage/scripts/install.sh                # only if Usage is wanted
bash usage/scripts/install-statusline.sh     # only if the Claude bar is wanted, and Usage installed
```

Each installer replaces only its own app: if `/Applications` holds a different app with the same
name, or a file that is not an app, it stops. The previous version goes to the Trash, and comes
back if the copy fails.

`install-statusline.sh` points Claude Code's status line at the Usage hook. If there was a status
line before, it saves that setting and the hook runs its command afterwards
(through `sh -c`, with the same JSON input), so it keeps showing. The hook, the saved setting and the
reading it records all live in `~/.claude/usage-widget/`; outside it, `settings.json` is backed up once
as `settings.json.before-usage`.
`--uninstall` puts the old setting back. Before running `install-statusline.sh`, and again after, tell your
user: Claude Code works the same (the hook prints nothing of its own, and a status line they had keeps
showing); if they had no status line before, some footer hints (such as `? for shortcuts`) no longer show,
because Claude Code hides them whenever a status line is set;
it changes their Claude Code status line setting; if they later replace their status line (for example
with `/statusline`), the Claude bar stops updating until this script runs again; and how to undo it.

## Step 6: check your work

Run the lines for the widgets you installed:

```bash
swift test --package-path usage/app                          # unit tests (needs full Xcode, see Step 1)
bash usage/scripts/test-statusline.sh                        # Claude bar only: the hook, in a throwaway home
/Applications/Usage.app/Contents/MacOS/Usage --print         # one line per bar
SHOTS=$(mktemp -d) && [ -d "$SHOTS" ] || echo "no temp folder: skip the two picture lines"   # a fresh folder for the pictures
USAGE_SNAPSHOT="$SHOTS/usage.png" /Applications/Usage.app/Contents/MacOS/Usage          # render, then look at it
AUDIO_SNAPSHOT="$SHOTS/audio.png" "/Applications/Audio Switcher.app/Contents/MacOS/Audio" # same for Audio Switcher
```

- `--print` exits 1 when any bar has no reading yet. Right after setup that is expected: the Claude
  bar says "no reading yet" until the user sends one message in Claude Code after
  `install-statusline.sh`. Ask them to, then press ↻ on the widget (or run `--print` again).
- The snapshot commands exit 1 if the picture could not be taken; then look at the widget on screen.

One real switch proves Audio Switcher works. It changes three things at once: where sound goes,
which microphone is used, and where alert sounds play. Ask first, saying that, and pick the row that
matches what they use now if there is one (sound and mic then stay the same; only where alert sounds
play may change). Tell them they can switch back by clicking their usual row, or in Control Center. Run it with one row title exactly as
written in `Config.swift`:

```bash
"/Applications/Audio Switcher.app/Contents/MacOS/Audio" --apply "Headset"    # prints ok, or the error
```

Open at Login for each installed widget (ask first; default yes). Read the state first; what to do
depends on it:

```bash
/Applications/Usage.app/Contents/MacOS/Usage --login-item status
"/Applications/Audio Switcher.app/Contents/MacOS/Audio" --login-item status
```

| `status` prints | Do |
|---|---|
| `notRegistered` | `<app binary> --login-item on`, then read `status` again |
| `enabled` | nothing: it is already on |
| `requiresApproval` | your user turns it on in System Settings > General > Login Items; then read `status` again |
| `notFound` | the app is not where macOS expects it: run its installer again, then start over |

## When something does not work

| What you see | What to do |
|---|---|
| A Bluetooth row says it could not connect | Ask your user to turn the device on (and out of its case). Still failing: System Settings > Privacy & Security > Bluetooth, allow Audio Switcher |
| A row's device "isn't available" and it is not Bluetooth | It is unplugged or renamed. Compare `Config.swift` with the Step 1 list |
| `CLAUDE_CONFIG_DIR` or `CODEX_HOME` is set (Claude Code or Codex keeps its files somewhere else) | Not supported: the installer, the hook and the widget use `~/.claude` and `~/.codex`. Tell your user that bar will not get readings, and leave it out |
| The Claude bar stays "no reading yet" after a reply | Check the plan and that `~/.claude/usage-widget/usage-snapshot.json` now exists |
| The Codex bar stays "no reading yet" | They need to run Codex once (a ChatGPT plan login, not an API key), then press ↻ |
| A snapshot command exits 1 | Your terminal may lack Screen Recording permission. Look at the widget on screen instead and ask your user what they see |
| The Claude bar shows a higher number than Claude's own usage page, and pressing ↻ after a new reply does not change it | The installed hook is older than this fix: update the repo, then run `bash usage/scripts/install-statusline.sh` again. After a reply or two, press ↻ |
| The Claude bar stopped updating later | Find which `statusLine` is in effect: a project's `.claude/settings.json` overrides `~/.claude/settings.json`. In a project file: remove its `statusLine` there (ask first). In the user file (for example after `/statusline`): run `install-statusline.sh` again. A Claude API key instead of a plan login has no weekly window |
| An installer says another app has the name | Leave it; ask your user what that app is |

## Before you hand back

Run `git status` and `git diff`. Only the four files in ground rule 7 should have changed, and none
should be committed. Tell your user those hold their details and should stay out of any public fork.

## Only your user can do these

- Install the Command Line Tools window, if it appears.
- Approve Open at Login in System Settings, and any permission prompt macOS shows.
- Install Homebrew, if it is needed and missing.
- Look at the widgets and say if they are right (drag them where they want; the position is saved).
- Check that each installed widget comes back after a restart.

## Removing everything

Ask first, and run only the block for an installed widget, from the repo root. `ID` is that
widget's bundle id from its `Info.plist`; the check makes sure the app in /Applications is this one
before touching it.

```bash
# Usage
ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' usage/Info.plist)
OLD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' /Applications/Usage.app/Contents/Info.plist 2>/dev/null)
if [ -n "$ID" ] && [ "$OLD" = "$ID" ]; then
  U=/Applications/Usage.app/Contents/MacOS/Usage
  [ "$($U --login-item status)" = notRegistered ] || $U --login-item off
  osascript -e "tell application id \"$ID\" to quit"; sleep 2
  mv /Applications/Usage.app ~/.Trash/"Usage-removed-$(date +%s).app" \
    && echo "Usage moved to the Trash" || echo "Usage could not be moved to the Trash"
else
  echo "Usage not removed: /Applications/Usage.app is missing, or is another app (${OLD:-none})"
fi

# Claude status line: only if install-statusline.sh was run. Separate from the app on purpose
# (it works even if the app is already gone). It restores the old setting and removes
# ~/.claude/usage-widget/ with the reading in it; it touches nothing it did not make.
[ -f ~/.claude/usage-widget/.owner ] && bash usage/scripts/install-statusline.sh --uninstall

# Audio Switcher
ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' audio-switcher/Info.plist)
A="/Applications/Audio Switcher.app"
OLD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$A/Contents/Info.plist" 2>/dev/null)
if [ -n "$ID" ] && [ "$OLD" = "$ID" ]; then
  [ "$("$A/Contents/MacOS/Audio" --login-item status)" = notRegistered ] || "$A/Contents/MacOS/Audio" --login-item off
  osascript -e "tell application id \"$ID\" to quit"; sleep 2
  mv "$A" ~/.Trash/"Audio-Switcher-removed-$(date +%s).app" \
    && echo "Audio Switcher moved to the Trash" || echo "Audio Switcher could not be moved to the Trash"
else
  echo "Audio Switcher not removed: the app is missing, or is another app (${OLD:-none})"
fi
```

`~/.claude/settings.json.before-usage` is the copy taken before the first status line change. Keep
it; it is the way back if anything in `settings.json` looks wrong later.

Left behind on purpose, for your user to delete if they want: the replaced and removed app copies in
the Trash, the spare copies in `usage/build/app.noindex/` and `audio-switcher/build/app.noindex/`, and
each app's saved window position (`defaults delete <bundle id>`).

## When the user changes something later

| They want | Edit | Then run |
|---|---|---|
| Different sound rows or devices | `audio-switcher/Config.swift` | `bash audio-switcher/install.sh` |
| Other bars, account, quiet hours | `usage/app/Sources/Usage/Config.swift` | `bash usage/scripts/install.sh` |
| Add the Claude bar | `sources` in `usage/app/Sources/Usage/Config.swift` | `bash usage/scripts/install.sh`, then `bash usage/scripts/install-statusline.sh` |
| Remove the Claude bar | `sources` in `usage/app/Sources/Usage/Config.swift` | `bash usage/scripts/install.sh`, then `bash usage/scripts/install-statusline.sh --uninstall` |
| Their old status line back | nothing | `bash usage/scripts/install-statusline.sh --uninstall` |
| A newer version of this repo | if `git status` shows none of their changes: `git pull`. If it does: `git stash push -m widget-config`, check `git stash list` shows `widget-config` on top, `git pull` (stop if it fails), then `git stash pop` | the installers for their widgets |

Design notes, including why each look and behavior was chosen: [docs/design.md](docs/design.md).
AppKit traps for small floating windows: [skills/macos-floating-widget/SKILL.md](skills/macos-floating-widget/SKILL.md).
