import Foundation

/// Parses one Codex session-log line carrying `rate_limits` (written after every Codex turn into
/// ~/.codex/sessions/**/rollout-*.jsonl). Returns the 7-day window, or nil for any other line.
public func codexReading(fromLine line: String) -> Reading? {
    guard line.contains("\"rate_limits\""),
          let data = line.data(using: .utf8),
          let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let ts = root["timestamp"] as? String,
          let observedAt = parseTimestamp(ts),
          // Only Codex's own usage event, so other data that happens to contain rate_limits is ignored.
          root["type"] as? String == "event_msg",
          let payload = root["payload"] as? [String: Any],
          payload["type"] as? String == "token_count",
          let limits = payload["rate_limits"] as? [String: Any]
    else { return nil }
    // Only the Codex subscription limit; other limits (if Codex ever logs them) are not this bar.
    if let id = limits["limit_id"] as? String, id != "codex" { return nil }
    for key in ["primary", "secondary"] {
        guard let w = limits[key] as? [String: Any],
              number(w["window_minutes"]) == 10080,
              let used = number(w["used_percent"]),
              let resets = number(w["resets_at"]) else { continue }
        return Reading(label: "Codex", usedPercent: used,
                       resetsAt: Date(timeIntervalSince1970: resets), observedAt: observedAt)
    }
    return nil
}

/// The newest Codex reading on this Mac. Looks at the `newestFiles` most recently modified session
/// files (failed or resumed runs can push the one with the latest reading down the list), reads only
/// their last `tailBytes` (a session file can be 80+ MB; a usage line is under 100 KB), and picks the
/// reading with the newest timestamp, since an older session can be written to after a newer one.
public func codexState(sessionsDir: URL, now: Date, newestFiles: Int = 20, tailBytes: Int = 1_000_000) -> BarState {
    let label = "Codex"
    var best: Reading?
    for url in newestJSONL(in: sessionsDir, limit: newestFiles) {
        for line in tailLines(of: url, bytes: tailBytes) {
            if let r = codexReading(fromLine: line), r.observedAt > (best?.observedAt ?? .distantPast) { best = r }
        }
    }
    guard let r = best else { return .unavailable(label: label, message: "no reading yet") }
    if r.resetsAt < now { return .resetSinceSeen(label: label, observedAt: r.observedAt) }
    return .reading(r)
}

func parseTimestamp(_ s: String) -> Date? {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = f.date(from: s) { return d }
    f.formatOptions = [.withInternetDateTime]
    return f.date(from: s)
}

func newestJSONL(in dir: URL, limit: Int) -> [URL] {
    let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
    guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: keys) else { return [] }
    var files: [(URL, Date)] = []
    for case let url as URL in e where url.pathExtension == "jsonl" {
        let v = try? url.resourceValues(forKeys: Set(keys))
        if v?.isRegularFile == true { files.append((url, v?.contentModificationDate ?? .distantPast)) }
    }
    return files.sorted { $0.1 > $1.1 }.prefix(limit).map { $0.0 }
}

func tailLines(of url: URL, bytes: Int) -> [String] {
    guard let h = try? FileHandle(forReadingFrom: url) else { return [] }
    defer { try? h.close() }
    let size = (try? h.seekToEnd()) ?? 0
    let start = size > UInt64(bytes) ? size - UInt64(bytes) : 0
    // Read one byte before the tail too: if it is a newline, the tail starts on a whole line.
    let from = start > 0 ? start - 1 : 0
    try? h.seek(toOffset: from)
    guard var data = try? h.readToEnd() else { return [] }
    if start > 0, let first = data.first {
        data = data.dropFirst()
        // The tail began mid-line: drop bytes through the first newline, so only whole lines remain.
        if first != UInt8(ascii: "\n") {
            guard let nl = data.firstIndex(of: UInt8(ascii: "\n")) else { return [] }
            data = data[data.index(after: nl)...]
        }
    }
    guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return [] }
    let lines = text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    return lines
}
