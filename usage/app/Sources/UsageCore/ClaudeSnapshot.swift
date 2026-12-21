import Foundation

/// Reads the Claude snapshot (the file named by claudeSnapshotFile in Config.swift), written by the
/// status line hook usage/statusline/usage-statusline.sh:
/// {"observed_at": epoch s, "account": "<email local-part>", "rate_limits": {"seven_day": {"used_percentage", "resets_at"}}}
/// `expectedAccount`: show only this account's pool (the part of its email before @); nil shows whichever is signed in.
public func claudeState(fileData: Data?, expectedAccount: String?, now: Date) -> BarState {
    let label = "Claude"
    guard let data = fileData,
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let observed = number(root["observed_at"]),
          let limits = root["rate_limits"] as? [String: Any],
          let week = limits["seven_day"] as? [String: Any],
          let used = number(week["used_percentage"]),
          let resets = number(week["resets_at"])
    else { return .unavailable(label: label, message: "no reading yet") }

    let account = root["account"] as? String ?? ""
    if let expected = expectedAccount, account != expected {
        return .unavailable(label: label, message: "other account: \(account.isEmpty ? "?" : account)")
    }
    let observedAt = Date(timeIntervalSince1970: observed)
    let resetsAt = Date(timeIntervalSince1970: resets)
    if resetsAt < now { return .resetSinceSeen(label: label, observedAt: observedAt) }
    return .reading(Reading(label: label, usedPercent: used, resetsAt: resetsAt, observedAt: observedAt))
}
