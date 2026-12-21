import XCTest
@testable import UsageCore

// Contract: this JSON is written by usage/statusline/usage-statusline.sh (the Claude Code status line hook).
// These tests parse that shape as written here; scripts/test-statusline.sh runs the hook itself
// and checks what it writes. Change one, run both.
final class ClaudeSnapshotTests: XCTestCase {
    let json = #"{"observed_at":1797800000,"account":"alex","rate_limits":{"seven_day":{"used_percentage":33,"resets_at":1798070400}}}"#
    let me = "alex"

    func testClaudeSnapshotOK() {
        let now = Date(timeIntervalSince1970: 1797800000 + 300)
        let state = claudeState(fileData: Data(json.utf8), expectedAccount: me, now: now)
        XCTAssertEqual(state, .reading(Reading(label: "Claude", usedPercent: 33,
            resetsAt: Date(timeIntervalSince1970: 1798070400), observedAt: Date(timeIntervalSince1970: 1797800000))))
    }

    func testClaudeResetPassed() {
        let now = Date(timeIntervalSince1970: 1798070400 + 60)
        XCTAssertEqual(claudeState(fileData: Data(json.utf8), expectedAccount: me, now: now),
                       .resetSinceSeen(label: "Claude", observedAt: Date(timeIntervalSince1970: 1797800000)))
    }

    func testClaudeMissingFile() {
        let now = Date(timeIntervalSince1970: 1797800000)
        XCTAssertEqual(claudeState(fileData: nil, expectedAccount: me, now: now),
                       .unavailable(label: "Claude", message: "no reading yet"))
        XCTAssertEqual(claudeState(fileData: Data(#"{"observed_at":1}"#.utf8), expectedAccount: me, now: now),
                       .unavailable(label: "Claude", message: "no reading yet"))
        XCTAssertEqual(claudeState(fileData: Data("garbage".utf8), expectedAccount: me, now: now),
                       .unavailable(label: "Claude", message: "no reading yet"))
    }

    func testNoAccountCheckShowsAnyAccount() {
        let other = json.replacingOccurrences(of: "alex", with: "sam")
        guard case .reading(let r) = claudeState(fileData: Data(other.utf8), expectedAccount: nil,
                                                 now: Date(timeIntervalSince1970: 1797800000)) else { return XCTFail("expected a reading") }
        XCTAssertEqual(r.usedPercent, 33)
    }

    func testClaudeOtherAccount() {
        let other = json.replacingOccurrences(of: "alex", with: "sam")
        XCTAssertEqual(claudeState(fileData: Data(other.utf8), expectedAccount: me, now: Date(timeIntervalSince1970: 1797800000)),
                       .unavailable(label: "Claude", message: "other account: sam"))
    }
}
