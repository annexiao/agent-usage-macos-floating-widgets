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
# Never backward: within the same account and window, a lower used_percentage (an idle session
# re-rendering an old number) is dropped. An equal one is written, so observed_at is when a session
# last confirmed the number (the widget's "ago"). Several sessions render at once, so the read,
# compare and write run under lockf, which macOS releases when the holder exits (a killed render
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
if [ -d "$dir" ] && printf '%s' "$input" | jq -e '.rate_limits.seven_day.used_percentage' >/dev/null 2>&1; then
  acct=$(jq -r '.oauthAccount.emailAddress // empty | split("@")[0]' "$HOME/.claude.json" 2>/dev/null)
  new=$(printf '%s' "$input" | jq -c --arg a "$acct" \
    '{observed_at: (now|floor), account: $a, rate_limits: {seven_day: .rate_limits.seven_day}}' 2>/dev/null)
  if [ -n "$new" ]; then
    # Compare and write, run while holding the lock.
    write='
      if [ -f "$SNAP" ]; then
        older=$(jq -n --argjson o "$(cat "$SNAP")" --argjson n "$NEW" "
          (\$o.account == \$n.account) and
          ((\$n.rate_limits.seven_day.resets_at < \$o.rate_limits.seven_day.resets_at) or
           (\$n.rate_limits.seven_day.resets_at == \$o.rate_limits.seven_day.resets_at and
            \$n.rate_limits.seven_day.used_percentage < \$o.rate_limits.seven_day.used_percentage))" 2>/dev/null || echo false)
        [ "$older" = true ] && exit 0
      fi
      printf "%s\n" "$NEW" > "$SNAP.tmp.$$" && mv -f "$SNAP.tmp.$$" "$SNAP"'
    snapfile="$dir/usage-snapshot.json"
    if [ -x /usr/bin/lockf ] && [ -z "${USAGE_HOOK_NO_LOCKF:-}" ]; then
      NEW="$new" SNAP="$snapfile" /usr/bin/lockf -k -s -t 1 "$dir/snapshot.lock" /bin/sh -c "$write"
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
      if [ -n "$lock" ]; then NEW="$new" SNAP="$snapfile" /bin/sh -c "$write"; rmdir "$lock" 2>/dev/null; fi
    fi
  fi
fi
prevcmd=$(jq -r '.command // empty' "$dir/previous-statusline.json" 2>/dev/null)
if [ -n "$prevcmd" ]; then
  umask "$userumask"
  printf '%s\n' "$input" | sh -c "$prevcmd"
fi
