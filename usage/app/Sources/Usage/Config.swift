import UsageCore

// Your setup. This is the only file to edit; rebuild with scripts/install.sh after a change.

/// Which bars to show, top to bottom: .claude, .codex, or both.
let sources: [Source] = [.claude, .codex]

/// Show only this Claude account's pool (the part of its email before @), for people who switch
/// accounts. nil = show whichever account Claude Code is signed in with.
let expectedClaudeAccount: String? = nil

/// Where the Claude reading is saved: the file scripts/install-statusline.sh's hook writes.
let claudeSnapshotFile = "~/.claude/usage-widget/usage-snapshot.json"

/// No automatic refresh in this window, local time. QuietHours.none = refresh around the clock.
let quietHours = QuietHours(from: (22, 30), to: (6, 30))
