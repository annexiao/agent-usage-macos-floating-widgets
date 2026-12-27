#!/bin/sh
# Claude Code status line hook for the Usage widget, installed by scripts/install-statusline.sh into
# ~/.claude/usage-widget/ (everything it writes stays in that folder).
# Claude Code pipes a JSON object to the status line command on every render. When it carries the
# 7-day subscription window (rate_limits.seven_day, subscription logins), save it to
# ~/.claude/usage-widget/usage-snapshot.json, the file the widget reads:
#   {"observed_at": epoch s, "account": email local-part, "rate_limits": {"seven_day": {...}}}
# Then hand the same JSON to the status line the user had before (saved by the installer in
# previous-statusline.json), so it keeps working.
#
# Only a session that just got a reply is written. An idle session keeps re-rendering the number from
# its own last reply, which can be too high as well as too low: usage can go down inside a window
# while the reset time stays the same. The sign of a new reply is cost.total_api_duration_ms
# or the reading itself differing from the session's previous render, kept in seen-<session id>. A session seen for the first
# time with a number is only recorded, unless there is no snapshot yet. observed_at is therefore when a
# reply last confirmed the number (the widget's "ago"); the latest reply wins. Several sessions render
# at once, so the write runs under lockf, which macOS releases when the holder exits (a killed render
# cannot leave a stale lock; macOS 14 and earlier lack lockf and use the mkdir lock below).
# A render that cannot get the lock within a second skips the write;
# the next render brings the number again. The write itself is atomic (temp file, then rename).
# jq ships in /usr/bin on macOS 15+; Homebrew puts it elsewhere, and the status line may run with a
# short PATH. Appended, not prepended, so the previous status line still finds the user's own tools first.
PATH="$PATH:/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"
userumask=$(umask)   # the previous status line runs with the user's own umask
umask 077
dir="$HOME/.claude/usage-widget"
input=$(cat)
# printf, not echo: macOS /bin/sh's echo turns the two characters \n inside a JSON string into a real
# newline, and jq then rejects the whole object.
(   # a subshell, so none of these names reach the previous status line
snapfile="$dir/usage-snapshot.json"
sid=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null | tr -cd 'A-Za-z0-9-')
api=$(printf '%s' "$input" | jq -r 'select(.cost.total_api_duration_ms != null)
  | [.cost.total_api_duration_ms, .rate_limits.seven_day.used_percentage, .rate_limits.seven_day.resets_at] | map(tostring) | join("/")' 2>/dev/null)
seen="$dir/seen-$sid"; fresh=true
if [ -d "$dir" ] && [ -n "$sid" ] && [ -n "$api" ]; then   # without these two fields, every render counts
  if [ ! -f "$seen" ]; then
    find "$dir" -maxdepth 1 -type f -name 'seen-*' -mtime +30 -delete 2>/dev/null
    if [ -f "$snapfile" ]; then fresh=false; printf '%s\n' "$api" > "$seen"; fi
  elif [ "$(cat "$seen")" = "$api" ]; then fresh=false
  fi
else
  seen=/dev/null
fi
if [ -d "$dir" ] && [ "$fresh" = true ] && printf '%s' "$input" | jq -e '.rate_limits.seven_day.used_percentage' >/dev/null 2>&1; then
  acct=$(jq -r '.oauthAccount.emailAddress // empty | split("@")[0]' "$HOME/.claude.json" 2>/dev/null)
  new=$(printf '%s' "$input" | jq -c --arg a "$acct" \
    '{observed_at: (now|floor), account: $a, rate_limits: {seven_day: .rate_limits.seven_day}}' 2>/dev/null)
  if [ -n "$new" ]; then
    # Run while holding the lock. The reply is marked as seen only once its number is saved.
    write='printf "%s\n" "$NEW" > "$SNAP.tmp.$$" && mv -f "$SNAP.tmp.$$" "$SNAP" && printf "%s\n" "$API" > "$SEEN"'
    if [ -x /usr/bin/lockf ] && [ -z "${USAGE_HOOK_NO_LOCKF:-}" ]; then
      NEW="$new" SNAP="$snapfile" API="$api" SEEN="$seen" /usr/bin/lockf -k -s -t 1 "$dir/snapshot.lock" /bin/sh -c "$write"
    else
      # macOS 14 and earlier have no lockf: a mkdir lock (atomic). A live session's lock is never
      # taken; one older than 30 s was left by a killed render and is cleared for the next render.
      lock="$dir/snapshot.lock.d"; tries=0
      until mkdir "$lock" 2>/dev/null; do
        tries=$((tries + 1))
        if [ "$tries" -ge 20 ]; then
          age=$(( $(date +%s) - $(/usr/bin/stat -f %m "$lock" 2>/dev/null || date +%s) ))
          [ "$age" -gt 30 ] && rmdir "$lock" 2>/dev/null
          lock=""; break
        fi
        sleep 0.05
      done
      if [ -n "$lock" ]; then NEW="$new" SNAP="$snapfile" API="$api" SEEN="$seen" /bin/sh -c "$write"; rmdir "$lock" 2>/dev/null; fi
    fi
  fi
fi
)
prevcmd=$(jq -r '.command // empty' "$dir/previous-statusline.json" 2>/dev/null)
if [ -n "$prevcmd" ]; then
  umask "$userumask"
  printf '%s\n' "$input" | sh -c "$prevcmd"
fi
