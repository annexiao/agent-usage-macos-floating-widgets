import Foundation

/// One observed usage reading for a 7-day pool.
public struct Reading: Equatable {
    public let label: String
    public let usedPercent: Double
    public let resetsAt: Date
    public let observedAt: Date

    public init(label: String, usedPercent: Double, resetsAt: Date, observedAt: Date) {
        self.label = label
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.observedAt = observedAt
    }
}

/// What one bar shows.
public enum BarState: Equatable {
    case reading(Reading)
    /// The last reading's window has reset and nothing has been observed since: balance unknown.
    case resetSinceSeen(label: String, observedAt: Date)
    case unavailable(label: String, message: String)

    public var label: String {
        switch self {
        case .reading(let r): return r.label
        case .resetSinceSeen(let l, _), .unavailable(let l, _): return l
        }
    }
}

public func remainingFraction(usedPercent: Double) -> Double {
    min(1, max(0, 1 - usedPercent / 100))
}

public func resetText(_ d: Date, tz: TimeZone = .current) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = tz
    f.dateFormat = "MM-dd HH:mm"
    return f.string(from: d)
}

public func ageText(_ seconds: TimeInterval) -> String {
    let s = max(0, seconds)
    if s < 90 { return "\(Int(s))s ago" }
    if s < 5400 { return "\(Int(s / 60))m ago" }
    if s < 172800 { return "\(Int((s / 3600).rounded()))h ago" }
    return "\(Int((s / 86400).rounded()))d ago"
}

func number(_ any: Any?) -> Double? {
    if let n = any as? NSNumber { return n.doubleValue }
    return nil
}

/// What to draw now. A reading whose window reset after it was read (between refreshes, or all night
/// during quiet hours) no longer says anything about the balance.
public func displayState(_ state: BarState, now: Date) -> BarState {
    if case .reading(let r) = state, r.resetsAt < now {
        return .resetSinceSeen(label: r.label, observedAt: r.observedAt)
    }
    return state
}

/// Time until a reset, counted down: "2d 17h 1m", "5h 0m", "42m", "<1m" (minutes rounded down).
public func countdownText(to target: Date, now: Date) -> String {
    let mins = Int(target.timeIntervalSince(now) / 60)
    if mins < 1 { return "<1m" }
    let d = mins / 1440, h = (mins % 1440) / 60, m = mins % 60
    if d > 0 { return "\(d)d \(h)h \(m)m" }
    if h > 0 { return "\(h)h \(m)m" }
    return "\(m)m"
}
