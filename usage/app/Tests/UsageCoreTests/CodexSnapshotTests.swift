import XCTest
@testable import UsageCore

final class CodexSnapshotTests: XCTestCase {
    var fixture: String {
        let url = Bundle.module.url(forResource: "codex-line", withExtension: "json", subdirectory: "Fixtures")!
        return try! String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    var dir: URL!

    override func setUp() {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("codex-\(UUID().uuidString)")
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    /// A rate_limits line with the given values, in the real record's shape.
    func line(used: Double, resets: Int, ts: String, primaryWindow: Int = 10080, secondary: String = "null") -> String {
        #"{"timestamp":"\#(ts)","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":\#(used),"window_minutes":\#(primaryWindow),"resets_at":\#(resets)},"secondary":\#(secondary),"plan_type":"plus"}}}"#
    }

    func write(_ name: String, _ text: String, mtime: Date) {
        let url = dir.appendingPathComponent(name)
        try! text.write(to: url, atomically: true, encoding: .utf8)
        try! FileManager.default.setAttributes([.modificationDate: mtime], ofItemAtPath: url.path)
    }

    let early = Date(timeIntervalSince1970: 1797800000)

    func testOtherLimitIdIsIgnored() {
        let other = #"{"timestamp":"2026-12-21T04:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"other","primary":{"used_percent":5,"window_minutes":10080,"resets_at":1798329600}}}}"#
        XCTAssertNil(codexReading(fromLine: other))
        XCTAssertNotNil(codexReading(fromLine: other.replacingOccurrences(of: "\"other\"", with: "\"codex\"")))
    }

    func testRateLimitsOutsideTheUsageEventAreIgnored() {
        let real = #"{"timestamp":"2026-12-21T04:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":5,"window_minutes":10080,"resets_at":1798329600}}}}"#
        XCTAssertNotNil(codexReading(fromLine: real))
        XCTAssertNil(codexReading(fromLine: real.replacingOccurrences(of: "\"token_count\"", with: "\"tool_output\"")))
        XCTAssertNil(codexReading(fromLine: real.replacingOccurrences(of: "\"event_msg\"", with: "\"response_item\"")))
    }

    func testCodexParsesFixture() {
        let r = codexReading(fromLine: fixture)
        XCTAssertEqual(r?.usedPercent, 19)
        XCTAssertEqual(r?.resetsAt, Date(timeIntervalSince1970: 1798329600))
        XCTAssertEqual(r?.observedAt.timeIntervalSince1970 ?? 0, 1797825600.0, accuracy: 0.001)
        XCTAssertEqual(r?.label, "Codex")
    }

    func testCodexPicksSecondaryWhen7d() {
        let l = line(used: 80, resets: 1798000000, ts: "2026-12-21T04:00:00.000Z", primaryWindow: 300,
                     secondary: #"{"used_percent":12.0,"window_minutes":10080,"resets_at":1798329600}"#)
        XCTAssertEqual(codexReading(fromLine: l)?.usedPercent, 12)
    }

    func testCodexSkipsMalformedLines() {
        let good = line(used: 19, resets: 1798329600, ts: "2026-12-21T04:00:00.000Z")
        write("a.jsonl", good + "\n" + #"{"timestamp":"2026-12-21T04:00:00.000Z","rate_limits":{"#, mtime: early)
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .reading(codexReading(fromLine: good)!))
    }

    func testCodexNewestObservationWins() {
        let older = line(used: 50, resets: 1798329600, ts: "2026-12-20T01:00:00.000Z")
        let newer = line(used: 19, resets: 1798329600, ts: "2026-12-21T04:00:00.000Z")
        write("a.jsonl", older, mtime: early.addingTimeInterval(100))   // newer mtime, older reading
        write("b.jsonl", newer, mtime: early)
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .reading(codexReading(fromLine: newer)!))
    }

    func testCodexNoFiles() {
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .unavailable(label: "Codex", message: "no reading yet"))
        XCTAssertEqual(codexState(sessionsDir: dir.appendingPathComponent("missing"), now: early),
                       .unavailable(label: "Codex", message: "no reading yet"))
    }

    func testCodexResetPassed() {
        write("a.jsonl", fixture, mtime: early)
        let r = codexReading(fromLine: fixture)!
        XCTAssertEqual(codexState(sessionsDir: dir, now: Date(timeIntervalSince1970: 1798329600 + 60)),
                       .resetSinceSeen(label: "Codex", observedAt: r.observedAt))
    }

    func testCodexTailOfLargeFile() {
        let filler = String(repeating: #"{"timestamp":"x","type":"other","payload":{"text":"\#(String(repeating: "a", count: 1000))"}}"# + "\n", count: 6000)
        write("big.jsonl", filler + fixture + "\n", mtime: early)
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .reading(codexReading(fromLine: fixture)!))
    }

    func testCodexFindsNestedSubdirectories() {
        let sub = dir.appendingPathComponent("2026/12/21")
        try! FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        try! fixture.write(to: sub.appendingPathComponent("rollout-x.jsonl"), atomically: true, encoding: .utf8)
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .reading(codexReading(fromLine: fixture)!))
    }

    func testCodexReadingBehindNewerFilesWithoutUsageStillFound() {
        // Six newer sessions without usage lines (failed or resumed runs) push the one with a reading down.
        write("old.jsonl", fixture, mtime: early)
        for i in 0..<6 { write("noise\(i).jsonl", #"{"timestamp":"x","type":"other"}"#, mtime: early.addingTimeInterval(Double(10 + i))) }
        XCTAssertEqual(codexState(sessionsDir: dir, now: early), .reading(codexReading(fromLine: fixture)!))
    }

    func testTailKeepsWholeLinesAtEveryCutPoint() {
        let url = dir.appendingPathComponent("tail.jsonl")
        try! "AAAA\nBBBB\nCCCC\n".write(to: url, atomically: true, encoding: .utf8)   // 15 bytes
        XCTAssertEqual(tailLines(of: url, bytes: 11), ["BBBB", "CCCC"])   // starts on the newline after AAAA
        XCTAssertEqual(tailLines(of: url, bytes: 10), ["BBBB", "CCCC"])   // starts right at BBBB
        XCTAssertEqual(tailLines(of: url, bytes: 9), ["CCCC"])            // starts inside BBBB
        XCTAssertEqual(tailLines(of: url, bytes: 100), ["AAAA", "BBBB", "CCCC"])
    }
}
