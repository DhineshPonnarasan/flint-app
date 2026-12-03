import XCTest
import FlintCore

/// Focused regression coverage for the rolling free-recovery token (policy v1).
/// The token returns at the last well-formed success + exactly 30 × 24h wall-clock
/// milliseconds. Local calendar fields, DST, reopen and clock rollback never alter that instant.
final class FlintRecoveryCooldownTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }
    private var utcCalendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    private let fingerprint = "v1|cooldown|instagram"
    private let cooldownMs = Int64(30 * 24 * 60 * 60 * 1000)
    /// Deterministic ledger signing. The simulator test runner has no Keychain entitlement, so
    /// the production install marker would be `.unknown` and every commit would be refused.
    private let ledgerAuthenticator = HMACRecoveryLedgerAuthenticator(
        key: Data(repeating: 0x0A, count: 32))

    private func utcDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    private func ms(_ date: Date) -> Int64 { FlintHistoryEvent.milliseconds(date) }
    private func date(_ milliseconds: Int64) -> Date { FlintHistoryEvent.date(milliseconds) }

    private func recovery(
        id: String,
        at: Date,
        missed: Date = utcDate(2025, 12, 20),
        reason: String? = StreakRecoveryPolicy.reason,
        originRoute: String? = StreakRecoveryPolicy.origin,
        breakEnd: Date? = nil,
        omitBreakEnd: Bool = false,
        timeZone: TimeZone? = nil
    ) -> FlintHistoryEvent {
        FlintHistoryEvent(
            type: .streakRecovered,
            session: id,
            at: at,
            id: id,
            timeZone: timeZone ?? TimeZone(identifier: "UTC")!,
            plannedEnd: at.addingTimeInterval(30 * 60),
            source: StreakRecoveryPolicy.origin,
            breakEnd: omitBreakEnd ? nil : (breakEnd ?? missed),
            reason: reason,
            originRoute: originRoute,
            grant: id,
            sessions: [id],
            recoveryEnd: at,
            name: "Streak recovery"
        )
    }

    private func tempDirectory(_ label: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("FlintCooldown-\(label)-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func protection(_ day: Date, at: Date, calendar: Calendar) -> StreakRecoveryProtection.BoundProfile {
        StreakRecoveryProtection.BoundProfile(
            fingerprint: fingerprint,
            applicationCount: 1,
            allowListMode: false,
            recoveryDay: calendar.startOfDay(for: day),
            missedDay: calendar.startOfDay(for: calendar.date(byAdding: .day, value: -1, to: day)!),
            frozenAtMs: ms(at),
            qualifiedSessionIds: ["recovery-session"],
            watchGeneration: RecoveryChallengeGuardStore.currentProcessGeneration
        )
    }

    private func seedCompleted(_ store: FlintHistoryStore, id: String, day: Date, minutes: Int,
                               grant: String?, calendar: Calendar) {
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        let end = start.addingTimeInterval(TimeInterval(minutes * 60))
        XCTAssertTrue(store.append(FlintHistoryEvent(
            type: .started, session: id, at: start, plannedEnd: end,
            tier: "easy", source: "manual", name: "Focus", grant: grant, timeZone: calendar.timeZone)))
        XCTAssertTrue(store.append(FlintHistoryEvent(
            type: .completed, session: id, at: end, timeZone: calendar.timeZone)))
        _ = store.read()
    }

    func testCooldownBoundaryIsExactlyThirty24HourDays() {
        let last = utcDate(2026, 1, 1, 12)
        let events = [recovery(id: "r1", at: last)]
        let boundary = last.addingTimeInterval(30 * 24 * 60 * 60)
        XCTAssertEqual(ms(boundary), ms(last) + cooldownMs)
        XCTAssertEqual(StreakRecoveryPolicy.nextTokenAvailableAt(events: events), ms(boundary))
        XCTAssertFalse(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: ms(boundary) - 1))
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: ms(boundary)))
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: ms(boundary) + 1))
    }

    func testMultipleSuccessesUseLatestWellFormedSuccess() {
        let older = recovery(id: "older", at: utcDate(2026, 1, 1, 12))
        let latest = recovery(id: "latest", at: utcDate(2026, 1, 6, 12))
        let events = [older, latest]
        let boundary = ms(latest.at) + cooldownMs
        XCTAssertEqual(StreakRecoveryPolicy.lastSuccessfulRecoveryAt(events: events), ms(latest.at))
        XCTAssertEqual(StreakRecoveryPolicy.nextTokenAvailableAt(events: events), boundary)
        XCTAssertFalse(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: boundary - 1))
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: boundary))
    }

    func testMalformedRecordsDoNotResetOrExtendCooldown() {
        let valid = recovery(id: "valid", at: utcDate(2026, 1, 1, 12))
        let malformed = [
            recovery(id: "no-reason", at: utcDate(2026, 1, 21, 12), reason: nil),
            recovery(id: "no-origin", at: utcDate(2026, 1, 22, 12), originRoute: nil),
            recovery(id: "no-break", at: utcDate(2026, 1, 23, 12), omitBreakEnd: true),
            recovery(id: "", at: utcDate(2026, 1, 24, 12)),
        ]
        let events = malformed + [valid]
        XCTAssertEqual(StreakRecoveryPolicy.lastSuccessfulRecoveryAt(events: events), ms(valid.at))
        XCTAssertEqual(StreakRecoveryPolicy.nextTokenAvailableAt(events: events), ms(valid.at) + cooldownMs)
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(
            events: events, nowMs: ms(valid.at) + cooldownMs))
    }

    func testCooldownCrossesDSTAsAbsoluteInstant() {
        // US spring-forward 2026-03-08; a calendar-day addition would shift this boundary.
        let beforeDst = utcDate(2026, 3, 7, 12)
        let events = [recovery(id: "dst", at: beforeDst)]
        let boundaryMs = ms(beforeDst) + cooldownMs
        XCTAssertEqual(StreakRecoveryPolicy.nextTokenAvailableAt(events: events), boundaryMs)
        XCTAssertFalse(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: boundaryMs - 1))
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: boundaryMs))
        XCTAssertEqual(utcCalendar.component(.hour, from: date(boundaryMs)), 12)
        XCTAssertEqual(calendar.component(.hour, from: date(boundaryMs)), 8)
    }

    func testEvaluateGatesAtExactBoundaryRegardlessOfLocalZone() {
        let boundary = utcDate(2026, 4, 6, 12)
        let today = calendar.startOfDay(for: boundary)
        let prior = calendar.date(byAdding: .day, value: -2, to: today)!
        let last = boundary.addingTimeInterval(-30 * 24 * 60 * 60)
        let recoveryEvent = recovery(
            id: "older", at: last,
            missed: calendar.date(byAdding: .day, value: -7, to: today)!,
            timeZone: calendar.timeZone,
        )
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: prior)!
        let sessionEnd = start.addingTimeInterval(30 * 60)
        let session = FlintHistorySessionSummary(
            id: "streak", name: "Focus", startedAt: start,
            endedAt: sessionEnd, outcome: .completed,
            inferred: false, route: nil,
            intervals: [DateInterval(start: start, end: sessionEnd)],
        )
        func evaluate(_ now: Date) -> StreakRecoveryPolicy.Eligibility {
            StreakRecoveryPolicy.evaluate(
                sessions: [session], events: [recoveryEvent], now: now, calendar: calendar,
                historyStart: calendar.date(byAdding: .day, value: -10, to: today)!, readable: true)
        }
        XCTAssertEqual(evaluate(boundary.addingTimeInterval(-0.001)),
                       .unavailable(reason: "token_cooldown"))
        if case .offer = evaluate(boundary) {} else {
            return XCTFail("expected an offer at the exact boundary")
        }
    }

    /// The authoritative store clock is used under the host lock; a caller-supplied `now`
    /// (for example stale UI state) cannot open a still-cooling token.
    func testCommitReevaluatesCooldownUnderStoreLock() {
        let cal = utcCalendar
        let today = cal.startOfDay(for: utcDate(2026, 10, 28, 12))
        let boundary = cal.date(bySettingHour: 18, minute: 0, second: 0, of: today)!
        let last = boundary.addingTimeInterval(-30 * 24 * 60 * 60)
        let directory = tempDirectory("locked")
        var clockNow = last.addingTimeInterval(-40 * 24 * 60 * 60)
        let store = FlintHistoryStore(
            directory: directory, clock: { clockNow }, calendar: cal, isHost: true,
            ledgerAuthenticator: ledgerAuthenticator,
            liveSelectionFingerprint: { self.fingerprint })
        _ = store.read()
        let seeded = recovery(id: "seeded", at: last,
                              missed: cal.date(byAdding: .day, value: -10, to: today)!,
                              timeZone: cal.timeZone)
        let log = directory.appendingPathComponent("events.jsonl")
        var line = try! JSONEncoder().encode(seeded)
        line.append(10)
        if let handle = FileHandle(forWritingAtPath: log.path) {
            handle.seekToEndOfFile(); handle.write(line); try? handle.close()
        } else {
            try? line.write(to: log)
        }
        clockNow = boundary.addingTimeInterval(-0.001)
        _ = store.read()
        seedCompleted(store, id: "streak", day: cal.date(byAdding: .day, value: -2, to: today)!,
                      minutes: 30, grant: nil, calendar: cal)
        seedCompleted(store, id: "recovery-session", day: today, minutes: 40,
                      grant: fingerprint, calendar: cal)

        let result = StreakRecoveryCommitter.tryCommit(
            store: store,
            now: boundary.addingTimeInterval(2 * 24 * 60 * 60), // ignored by design
            calendar: cal,
            recoveryId: "must-not-commit",
            protection: protection(today, at: clockNow, calendar: cal),
        )
        guard case .rejected(let reason) = result else {
            return XCTFail("expected token_cooldown rejection, got \(result)")
        }
        XCTAssertEqual(reason, "token_cooldown")
        XCTAssertEqual(store.read().events.filter { $0.type == .streakRecovered }.count, 1)
    }

    /// Recovery is reconstructed from the durable event log after a new store instance
    /// (process restart/reopen). Rolling the clock back cannot shorten the remaining wait.
    func testSuccessSurvivesReopenAndClockRollbackDoesNotShortenCooldown() {
        let cal = utcCalendar
        let today = cal.startOfDay(for: utcDate(2026, 10, 28, 12))
        let boundary = cal.date(bySettingHour: 18, minute: 0, second: 0, of: today)!
        let directory = tempDirectory("persist")
        var clockNow = boundary.addingTimeInterval(-40 * 24 * 60 * 60)
        let store = FlintHistoryStore(
            directory: directory, clock: { clockNow }, calendar: cal, isHost: true,
            ledgerAuthenticator: ledgerAuthenticator,
            liveSelectionFingerprint: { self.fingerprint })
        _ = store.read()
        clockNow = boundary
        seedCompleted(store, id: "streak", day: cal.date(byAdding: .day, value: -2, to: today)!,
                      minutes: 30, grant: nil, calendar: cal)
        seedCompleted(store, id: "recovery-session", day: today, minutes: 40,
                      grant: fingerprint, calendar: cal)
        guard case .success = StreakRecoveryCommitter.tryCommit(
            store: store, calendar: cal, recoveryId: "persist-cooldown",
            protection: protection(today, at: boundary, calendar: cal)) else {
            return XCTFail("expected first recovery to commit")
        }

        let rolledBack = FlintHistoryStore(
            directory: directory, clock: { boundary.addingTimeInterval(-0.001) },
            calendar: cal, isHost: true,
            ledgerAuthenticator: ledgerAuthenticator,
            liveSelectionFingerprint: { self.fingerprint })
        let events = rolledBack.read().events
        XCTAssertEqual(events.filter { $0.type == .streakRecovered }.count, 1)
        XCTAssertEqual(StreakRecoveryPolicy.lastSuccessfulRecoveryAt(events: events), ms(boundary))
        XCTAssertEqual(StreakRecoveryPolicy.nextTokenAvailableAt(events: events), ms(boundary) + cooldownMs)
        XCTAssertFalse(StreakRecoveryPolicy.tokenAvailable(events: events, nowMs: ms(boundary) - 1))

        let reopenedAtBoundary = FlintHistoryStore(
            directory: directory,
            clock: { boundary.addingTimeInterval(30 * 24 * 60 * 60) },
            calendar: cal, isHost: true,
            ledgerAuthenticator: ledgerAuthenticator,
            liveSelectionFingerprint: { self.fingerprint })
        XCTAssertTrue(StreakRecoveryPolicy.tokenAvailable(
            events: reopenedAtBoundary.read().events,
            nowMs: ms(boundary.addingTimeInterval(30 * 24 * 60 * 60))))
    }
}
