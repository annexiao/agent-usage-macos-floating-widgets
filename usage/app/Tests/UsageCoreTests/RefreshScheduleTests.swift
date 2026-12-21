import XCTest
@testable import UsageCore

final class RefreshScheduleTests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "America/Los_Angeles")!; return c }()
    func at(_ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: h, minute: m))! }

    func testQuietHoursBoundaries() {
        XCTAssertFalse(isQuietTime(at(22, 29), calendar: cal))
        XCTAssertTrue(isQuietTime(at(22, 30), calendar: cal))
        XCTAssertTrue(isQuietTime(at(3, 0), calendar: cal))
        XCTAssertTrue(isQuietTime(at(6, 29), calendar: cal))
        XCTAssertFalse(isQuietTime(at(6, 30), calendar: cal))
    }

    func testAutoRefreshHourly() {
        XCTAssertTrue(shouldAutoRefresh(now: at(10, 0), lastRefresh: nil, calendar: cal))
        XCTAssertFalse(shouldAutoRefresh(now: at(10, 59), lastRefresh: at(10, 0), calendar: cal))
        XCTAssertTrue(shouldAutoRefresh(now: at(11, 0), lastRefresh: at(10, 0), calendar: cal))
    }

    func testNoAutoRefreshAtNightButFirstMorningTickRefreshes() {
        XCTAssertFalse(shouldAutoRefresh(now: at(23, 30), lastRefresh: at(21, 0), calendar: cal))
        XCTAssertFalse(shouldAutoRefresh(now: at(2, 0), lastRefresh: nil, calendar: cal))
        XCTAssertTrue(shouldAutoRefresh(now: at(6, 30), lastRefresh: at(21, 0).addingTimeInterval(-86400), calendar: cal))  // last night 21:00
    }

    func testDaytimeWindowNotCrossingMidnight() {
        let lunch = QuietHours(from: (12, 0), to: (13, 0))
        XCTAssertFalse(isQuietTime(at(11, 59), quiet: lunch, calendar: cal))
        XCTAssertTrue(isQuietTime(at(12, 0), quiet: lunch, calendar: cal))
        XCTAssertFalse(isQuietTime(at(13, 0), quiet: lunch, calendar: cal))
        XCTAssertFalse(isQuietTime(at(23, 0), quiet: lunch, calendar: cal))
    }

    func testNoQuietHoursRefreshesAtNight() {
        XCTAssertFalse(isQuietTime(at(3, 0), quiet: .none, calendar: cal))
        XCTAssertTrue(shouldAutoRefresh(now: at(3, 0), lastRefresh: at(1, 0), quiet: .none, calendar: cal))
    }

    func testHeaderTime() {
        XCTAssertEqual(refreshTimeText(at(14, 2), calendar: cal), "14:02")
    }
}
