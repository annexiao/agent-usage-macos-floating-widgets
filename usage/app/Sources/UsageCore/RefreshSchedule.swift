import Foundation

/// Auto refresh once an hour, never inside the quiet window (local time).
/// The manual refresh button ignores this.
public let autoRefreshInterval: TimeInterval = 3600

/// A daily window with no auto refresh, e.g. 22:30 to 06:30. It may cross midnight.
/// Equal start and end means no quiet time at all.
public struct QuietHours: Equatable {
    public let startMinute: Int   // minutes after midnight
    public let endMinute: Int
    public init(from start: (hour: Int, minute: Int), to end: (hour: Int, minute: Int)) {
        startMinute = start.hour * 60 + start.minute
        endMinute = end.hour * 60 + end.minute
    }
    public static let none = QuietHours(from: (0, 0), to: (0, 0))
    public static let night = QuietHours(from: (22, 30), to: (6, 30))
}

public func isQuietTime(_ now: Date, quiet: QuietHours = .night, calendar: Calendar = .current) -> Bool {
    let c = calendar.dateComponents([.hour, .minute], from: now)
    let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
    let s = quiet.startMinute, e = quiet.endMinute
    if s == e { return false }
    return s < e ? (m >= s && m < e) : (m >= s || m < e)
}

public func shouldAutoRefresh(now: Date, lastRefresh: Date?, quiet: QuietHours = .night, calendar: Calendar = .current) -> Bool {
    if isQuietTime(now, quiet: quiet, calendar: calendar) { return false }
    guard let last = lastRefresh else { return true }
    return now.timeIntervalSince(last) >= autoRefreshInterval
}

public func refreshTimeText(_ d: Date, calendar: Calendar = .current) -> String {
    let c = calendar.dateComponents([.hour, .minute], from: d)
    return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
}
