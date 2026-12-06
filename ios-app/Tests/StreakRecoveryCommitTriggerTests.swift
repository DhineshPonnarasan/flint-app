import XCTest
import FlintCore
@testable import Flint

/// App-layer regression: the recovery card must attempt a durable commit when the
/// challenge is satisfied with intact enforcement, and must never treat the success
/// copy itself as a commit trigger (that was unreachable before this fix).
final class StreakRecoveryCommitTriggerTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private let fingerprint = "v1|commit-trigger|instagram"
    private var today: Date {
        calendar.date(from: DateComponents(year: 2026, month: 10, day: 28))!
    }

    private func at(_ offset: Int, hour: Int = 18) -> Date {
        let day = calendar.date(byAdding: .day, value: offset, to: today)!
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func session(id: String, offset: Int, minutes: Int, grant: String? = nil)
        -> (FlintHistorySessionSummary, [FlintHistoryEvent]) {
        let start = at(offset, hour: 9)
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        let summary = FlintHistorySessionSummary(
            id: id, name: "Focus", startedAt: start, endedAt: end,
            outcome: .completed, inferred: false, route: nil,
            intervals: [DateInterval(start: start, end: end)]
        )
        let events = [
            FlintHistoryEvent(type: .started, session: id, at: start, plannedEnd: end,
                              tier: "easy", source: "manual", name: "Focus",
                              grant: grant, timeZone: calendar.timeZone),
            FlintHistoryEvent(type: .completed, session: id, at: end, timeZone: calendar.timeZone),
        ]
        return (summary, events)
    }

    private func fixture() -> (FlintHistorySummary, [FlintHistoryEvent],
                               StreakRecoveryProtection.BoundProfile, Date, Date?) {
        let (prior, priorEvents) = session(id: "prior", offset: -2, minutes: 5)
        let (qualified, qualifiedEvents) = session(id: "qualified", offset: 0, minutes: 15,
                                                   grant: fingerprint)
        let sessions = [prior, qualified]
        let events = priorEvents + qualifiedEvents
        let summary = FlintHistorySummary(
            availability: .value, sessions: sessions, days: [], streak: 1, bestRecordedStreak: 1
        )
        let protection = StreakRecoveryProtection.BoundProfile(
            fingerprint: fingerprint,
            applicationCount: 1,
            allowListMode: false,
            recoveryDay: calendar.startOfDay(for: today),
            missedDay: calendar.startOfDay(for: at(-1)),
            frozenAtMs: 0,
            watchGeneration: RecoveryChallengeGuardStore.currentProcessGeneration
        )
        return (summary, events, protection, at(0, hour: 18),
                calendar.date(byAdding: .day, value: -40, to: today))
    }

    func testSatisfiedChallengeWithIntactEnforcementTriggersCommit() {
        let (summary, events, protection, now, historyStart) = fixture()
        let ui = StreakRecoveryPresentation.ui(
            summary: summary, events: events, now: now, calendar: calendar,
            historyStart: historyStart, protection: protection, enforcementIntact: true
        )
        guard case .offer(_, let required, let progress, _, let status, _, _) = ui else {
            return XCTFail("expected an offer, got \(ui)")
        }
        XCTAssertEqual(required, 15)
        XCTAssertEqual(progress, 15)
        XCTAssertEqual(status, StreakRecoveryPresentation.confirming)
        XCTAssertTrue(ui.shouldAttemptRecoveryCommit)
        XCTAssertEqual(ui.commitTaskID, "confirming")
        // Success copy is not presented before the durable commit.
        XCTAssertNotEqual(status, StreakRecoveryPresentation.success)
    }

    func testDegradedEnforcementNeverTriggersCommit() {
        let (summary, events, protection, now, historyStart) = fixture()
        let ui = StreakRecoveryPresentation.ui(
            summary: summary, events: events, now: now, calendar: calendar,
            historyStart: historyStart, protection: protection, enforcementIntact: false
        )
        guard case .offer(_, _, _, _, let status, _, _) = ui else {
            return XCTFail("expected an offer, got \(ui)")
        }
        XCTAssertEqual(status, StreakRecoveryPresentation.protectionDegraded)
        XCTAssertFalse(ui.shouldAttemptRecoveryCommit)
        XCTAssertEqual(ui.commitTaskID, "idle")
    }

    func testSuccessCopyCannotBeUsedAsCommitTrigger() {
        let successCard = StreakRecoveryPresentation.Ui.offer(
            missedLabel: "missed", requiredMinutes: 15, progressMinutes: 15,
            expiresLabel: "expires", statusLine: StreakRecoveryPresentation.success,
            protectedAppsLabel: "Block-list locked: 1 apps", accessibilityLabel: "recovery"
        )
        XCTAssertFalse(successCard.shouldAttemptRecoveryCommit)
        XCTAssertEqual(successCard.commitTaskID, "idle")
    }
}
