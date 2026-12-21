import XCTest
@testable import UsageCore

final class ModelTests: XCTestCase {
    func testRemainingClamps() {
        XCTAssertEqual(remainingFraction(usedPercent: 19), 0.81, accuracy: 1e-9)
        XCTAssertEqual(remainingFraction(usedPercent: 130), 0)
        XCTAssertEqual(remainingFraction(usedPercent: -5), 1)
    }

    func testResetTextUTC() {
        XCTAssertEqual(resetText(Date(timeIntervalSince1970: 1798329600), tz: TimeZone(identifier: "UTC")!), "12-27 00:00")
    }

    func testAgeBuckets() {
        XCTAssertEqual(ageText(30), "30s ago")
        XCTAssertEqual(ageText(1920), "32m ago")
        XCTAssertEqual(ageText(7200), "2h ago")
        XCTAssertEqual(ageText(200000), "2d ago")
    }
}

final class DisplayStateTests: XCTestCase {
    let r = Reading(label: "Claude", usedPercent: 96, resetsAt: Date(timeIntervalSince1970: 2000), observedAt: Date(timeIntervalSince1970: 1000))

    func testReadingTurnsGrayWhenResetPassesBetweenRefreshes() {
        // Read at t=1500 (before the reset), drawn again at t=2060 with no new read.
        XCTAssertEqual(displayState(.reading(r), now: Date(timeIntervalSince1970: 2060)),
                       .resetSinceSeen(label: "Claude", observedAt: r.observedAt))
    }

    func testReadingStaysBeforeReset() {
        XCTAssertEqual(displayState(.reading(r), now: Date(timeIntervalSince1970: 1999)), .reading(r))
    }
}

final class CountdownTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func at(_ d: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date { now.addingTimeInterval(Double(((d * 24 + h) * 60 + m) * 60 + s)) }

    func testDaysHoursMinutes() { XCTAssertEqual(countdownText(to: at(2, 17, 1, 30), now: now), "2d 17h 1m") }
    func testUnderADay() { XCTAssertEqual(countdownText(to: at(0, 5, 0), now: now), "5h 0m") }
    func testUnderAnHour() { XCTAssertEqual(countdownText(to: at(0, 0, 42), now: now), "42m") }
    func testLastMinute() { XCTAssertEqual(countdownText(to: at(0, 0, 0, 20), now: now), "<1m") }
    func testZeroHoursKeptWithDays() { XCTAssertEqual(countdownText(to: at(3, 0, 7), now: now), "3d 0h 7m") }
}
