// Usage: a desktop widget with one bar each for Claude and Codex 7-day usage, filled as it is used.
// Reads local snapshots only: the Claude reading (claudeSnapshotFile in Config.swift, written by the
// Claude Code status line hook)
// and the newest rate_limits record in ~/.codex/sessions. Design: docs/design.md.
import AppKit
import ServiceManagement
import UsageCore

let args = CommandLine.arguments

// `Usage --print`: one line per bar, then exit. Exit 1 if any bar has no reading yet (gray state),
// which is expected right after setup, before the first Claude message or Codex run.
if args.count == 2, args[1] == "--print" {
    let now = Date()
    let states = readStates(now: now)
    for s in states { print(printLine(s, now: now)) }
    exit(states.allSatisfy { if case .reading = $0 { return true } else { return false } } ? 0 : 1)
}

// `Usage --login-item on|off|status`: set or read Open at Login for this app bundle, then exit.
if args.count == 3, args[1] == "--login-item" {
    let svc = SMAppService.mainApp
    do {
        switch args[2] {
        case "on": try svc.register()
        case "off": try svc.unregister()
        default: break
        }
    } catch { print("error: \(error.localizedDescription)"); exit(1) }
    print(["notRegistered", "enabled", "requiresApproval", "notFound"][min(svc.status.rawValue, 3)])
    exit(0)
}

let app = NSApplication.shared
let delegate = Controller()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
