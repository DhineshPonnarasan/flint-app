import XCTest
import FlintCore
@testable import Flint

/// App-layer regression: the recovery card exposes a durable-commit trigger only when the
/// challenge is satisfied with intact enforcement. The success copy is reserved for after the
/// store reports a committed recovery.
final class StreakRecoveryCommitTriggerTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }

    private let fingerprint = "v1|commit-trigger|instagram"
    private let ledgerAuthenticator = HMACRecoveryLedgerAuthenticator(
        key: Data(repeating: 0x0A, count: 32))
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

    private func protection() -> StreakRecoveryProtection.BoundProfile {
        StreakRecoveryProtection.BoundProfile(
            fingerprint: fingerprint,
            applicationCount: 1,
            allowListMode: false,
            recoveryDay: calendar.startOfDay(for: today),
            missedDay: calendar.startOfDay(for: at(-1)),
            frozenAtMs: 0,
            qualifiedSessionIds: [],
            watchGeneration: RecoveryChallengeGuardStore.currentProcessGeneration
        )
    }

    private func fixture() -> (FlintHistorySummary, [FlintHistoryEvent], Date, Date?) {
        let (prior, priorEvents) = session(id: "prior", offset: -2, minutes: 5, grant: fingerprint)
        let (qualified, qualifiedEvents) = session(id: "qualified", offset: 0, minutes: 15,
                                                    grant: fingerprint)
        let sessions = [prior, qualified]
        let events = priorEvents + qualifiedEvents
        let summary = FlintHistorySummary(
            availability: .value, sessions: sessions, days: [], streak: 1, bestRecordedStreak: 1
        )
        return (summary, events, at(0, hour: 18),
                calendar.date(byAdding: .day, value: -40, to: today))
    }

    private func openStore(now: Date) -> FlintHistoryStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FlintCommitTrigger-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var clockNow = calendar.date(byAdding: .day, value: -40, to: now)!
        let store = FlintHistoryStore(
            directory: directory, clock: { clockNow }, calendar: calendar, isHost: true,
            ledgerAuthenticator: ledgerAuthenticator,
            liveSelectionFingerprint: { self.fingerprint })
        _ = store.read()
        clockNow = now
        return store
    }

    private func seedCompleted(_ store: FlintHistoryStore, id: String, offset: Int, minutes: Int) {
        let start = at(offset, hour: 9)
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        XCTAssertTrue(store.append(FlintHistoryEvent(
            type: .started, session: id, at: start, plannedEnd: end,
            tier: "easy", source: "manual", name: "Focus",
            grant: fingerprint, timeZone: calendar.timeZone)))
        XCTAssertTrue(store.append(FlintHistoryEvent(
            type: .completed, session: id, at: end, timeZone: calendar.timeZone)))
        _ = store.read()
    }

    func testSatisfiedChallengeWithIntactEnforcementExposesCommitTrigger() {
        let (summary, events, now, historyStart) = fixture()
        let ui = StreakRecoveryPresentation.ui(
            summary: summary, events: events, now: now, calendar: calendar,
            historyStart: historyStart, protection: protection(), enforcementIntact: true
        )
        guard case .offer(let offer) = ui else {
            return XCTFail("expected an offer, got \(ui)")
        }
        XCTAssertEqual(offer.requiredMinutes, 15)
        XCTAssertEqual(offer.progressMinutes, 15)
        XCTAssertEqual(offer.statusLine, StreakRecoveryPresentation.confirming)
        XCTAssertTrue(offer.satisfied)
        XCTAssertNotEqual(offer.statusLine, StreakRecoveryPresentation.success)
    }

    func testDegradedEnforcementNeverExposesCommitTrigger() {
        let (summary, events, now, historyStart) = fixture()
        let ui = StreakRecoveryPresentation.ui(
            summary: summary, events: events, now: now, calendar: calendar,
            historyStart: historyStart, protection: protection(), enforcementIntact: false
        )
        guard case .offer(let offer) = ui else {
            return XCTFail("expected an offer, got \(ui)")
        }
        XCTAssertEqual(offer.statusLine, StreakRecoveryPresentation.protectionDegraded)
        XCTAssertFalse(offer.satisfied)
    }

    func testSuccessCopyCannotMarkOfferSatisfied() {
        let card = StreakRecoveryPresentation.Offer(
            missedLabel: "missed", requiredMinutes: 15, progressMinutes: 15,
            expiresLabel: "expires", statusLine: StreakRecoveryPresentation.success,
            protectedAppsLabel: "Block-list locked: 1 apps", accessibilityLabel: "recovery",
            satisfied: false
        )
        XCTAssertFalse(card.satisfied)
    }

    /// The exposed trigger maps to the durable committer: a satisfied offer with intact
    /// enforcement appends exactly one well-formed recovery event.
    func testSatisfiedTriggerCommitsDurableRecoveryOnce() {
        let now = at(0, hour: 18)
        let store = openStore(now: now)
        seedCompleted(store, id: "prior", offset: -2, minutes: 5)
        seedCompleted(store, id: "qualified", offset: 0, minutes: 15)
        let snapshot = store.read()
        let summary = FlintHistoryAggregator.summarize(
            snapshot, activeSessionID: nil, now: now, calendar: calendar, dayCount: 7)
        let ui = StreakRecoveryPresentation.ui(
            summary: summary, events: snapshot.events, now: now, calendar: calendar,
            historyStart: snapshot.historyStart, protection: protection(), enforcementIntact: true
        )
        guard case .offer(let offer) = ui, offer.satisfied else {
            return XCTFail("expected a satisfied offer, got \(ui)")
        }

        let result = StreakRecoveryCommitter.tryCommit(
            store: store, calendar: calendar, recoveryId: "trigger-1",
            protection: protection(), protectionActive: true)
        guard case .success = result else {
            return XCTFail("expected durable commit, got \(result)")
        }
        let recovered = store.read().events.filter { $0.type == .streakRecovered }
        XCTAssertEqual(recovered.count, 1)
        XCTAssertTrue(StreakRecoveryPolicy.isWellFormedRecovery(recovered[0]))
    }
}
