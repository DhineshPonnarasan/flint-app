import XCTest
import FlintCore

/// Comparable streak lifecycle fixtures shared conceptually with Android
/// `FocusStreakLifecycleTest`. Scenario IDs S01–S20 match across platforms.
final class FlintHistoryStreakLifecycleTests: XCTestCase {
    private var ny: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }
    /// Local noon on 2026-10-28 America/New_York.
    private var todayNoon: Date {
        ny.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 12))!
    }
    private var today: Date { ny.startOfDay(for: todayNoon) }
    private var historyStart: Date { ny.date(byAdding: .day, value: -30, to: today)! }

    private func at(dayOffset: Int, hour: Int = 9) -> Date {
        let day = ny.date(byAdding: .day, value: dayOffset, to: today)!
        return ny.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
    }

    private func started(dayOffset: Int, id: String? = nil, hour: Int = 9,
                         timeConfidence: FlintEventTimeConfidence? = nil) -> FlintHistoryEvent {
        let start = at(dayOffset: dayOffset, hour: hour)
        return FlintHistoryEvent(type: .started, session: id ?? "s\(dayOffset)", at: start,
                                 plannedEnd: start.addingTimeInterval(3600), tier: "easy",
                                 source: "manual", name: "Focus", timeConfidence: timeConfidence)
    }

    private func completed(dayOffset: Int, id: String? = nil, hour: Int = 10) -> FlintHistoryEvent {
        FlintHistoryEvent(type: .completed, session: id ?? "s\(dayOffset)",
                          at: at(dayOffset: dayOffset, hour: hour))
    }

    private func endedEarly(dayOffset: Int, id: String? = nil) -> FlintHistoryEvent {
        FlintHistoryEvent(type: .endedEarly, session: id ?? "s\(dayOffset)",
                          at: at(dayOffset: dayOffset, hour: 9).addingTimeInterval(1800),
                          route: "manual_stop")
    }

    private func passOnly(dayOffset: Int = 0) -> FlintHistoryEvent {
        FlintHistoryEvent(type: .passUsed, session: "pass-\(dayOffset)",
                          at: at(dayOffset: dayOffset, hour: 11),
                          sessions: ["other"],
                          recoveryEnd: at(dayOffset: dayOffset, hour: 12))
    }

    private func completedDays(_ offsets: Int...) -> [FlintHistoryEvent] {
        offsets.flatMap { [started(dayOffset: $0), completed(dayOffset: $0)] }
    }

    private func summarize(_ events: [FlintHistoryEvent], now: Date? = nil,
                           historyStart: Date? = nil, calendar: Calendar? = nil,
                           active: String? = nil,
                           availability: FlintHistoryAvailability? = nil) -> FlintHistorySummary {
        let cal = calendar ?? ny
        let state: FlintHistoryAvailability
        if let availability {
            state = availability
        } else if events.isEmpty {
            state = .empty
        } else {
            state = .value
        }
        return FlintHistoryAggregator.summarize(
            .init(events: events,
                  historyStart: historyStart ?? self.historyStart,
                  availability: state),
            activeSessionID: active,
            now: now ?? todayNoon,
            calendar: cal,
            dayCount: 7)
    }

    func testS01_fiveConsecutiveCompletedDays() {
        let result = summarize(completedDays(-4, -3, -2, -1, 0))
        XCTAssertEqual(result.streak, 5)
        XCTAssertEqual(result.bestRecordedStreak, 5)
    }

    func testS02_todayIncompleteYesterdayCompleted() {
        let result = summarize(completedDays(-2, -1))
        XCTAssertEqual(result.streak, 2)
        XCTAssertEqual(result.bestRecordedStreak, 2)
    }

    func testS03_oneFullMissedDayBreaksCurrent() {
        let result = summarize(completedDays(-4, -3, -2))
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 3)
        XCTAssertEqual(result.sessions.filter { $0.outcome == .completed }.count, 3)
    }

    func testS04_returnAfterOneMissedDayStartsOne() {
        let result = summarize(completedDays(-4, -3, -2, 0))
        XCTAssertEqual(result.streak, 1)
        XCTAssertEqual(result.bestRecordedStreak, 3)
    }

    func testS05_threeConsecutiveMissedDays() {
        let result = summarize(completedDays(-5, -4))
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 2)
    }

    func testS06_multipleCompletionsSameDayCountOnce() {
        let events = [
            started(dayOffset: 0, id: "a", hour: 8), completed(dayOffset: 0, id: "a", hour: 9),
            started(dayOffset: 0, id: "b", hour: 11), completed(dayOffset: 0, id: "b", hour: 12),
            started(dayOffset: -1, id: "c"), completed(dayOffset: -1, id: "c"),
        ]
        let result = summarize(events)
        XCTAssertEqual(result.streak, 2)
        XCTAssertEqual(result.bestRecordedStreak, 2)
        XCTAssertEqual(result.days.last?.completed, 2)
    }

    func testS07_startedButIncompleteDoesNotCredit() {
        // Planned end must still be in the future or the active ID alone cannot stay RUNNING.
        let start = at(dayOffset: 0, hour: 11)
        let planned = at(dayOffset: 0, hour: 14)
        let event = FlintHistoryEvent(type: .started, session: "s0", at: start, plannedEnd: planned,
                                      tier: "easy", source: "manual", name: "Focus")
        let result = summarize([event], active: "s0")
        XCTAssertEqual(result.sessions.single.outcome, .running)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS08_unconfirmedDoesNotCredit() {
        let result = summarize([started(dayOffset: -1)])
        XCTAssertEqual(result.sessions.single.outcome, .unconfirmed)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS09_interruptedEndedEarlyDoesNotCreditStreak() {
        let result = summarize([started(dayOffset: 0), endedEarly(dayOffset: 0)])
        XCTAssertEqual(result.sessions.single.outcome, .endedEarly)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS10_emergencyPassWithoutCompletedFocus() {
        let result = summarize([passOnly()])
        XCTAssertTrue(result.sessions.isEmpty)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS11_historyStartCutsStreak() {
        let start = ny.date(byAdding: .day, value: -1, to: today)!
        let result = summarize(completedDays(-3, -2, -1, 0), historyStart: start)
        XCTAssertEqual(result.streak, 2)
        XCTAssertEqual(result.bestRecordedStreak, 2)
    }

    func testS12_emptyHistory() {
        let result = summarize([])
        XCTAssertEqual(result.availability, .empty)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS13_unavailableHistory() {
        let result = summarize([], availability: .unavailable)
        XCTAssertEqual(result.availability, .unavailable)
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    func testS14_localMidnightBoundaryUsesEndDay() {
        let end = today.addingTimeInterval(60)
        let start = end.addingTimeInterval(-3600)
        let events = [
            FlintHistoryEvent(type: .started, session: "midnight", at: start, plannedEnd: end,
                              tier: "easy", source: "manual", name: "Focus"),
            FlintHistoryEvent(type: .completed, session: "midnight", at: end),
        ]
        let result = summarize(events)
        XCTAssertEqual(result.streak, 1)
        XCTAssertEqual(result.days.last?.completed, 1)
    }

    func testS15_dstSpringForwardConsecutiveDays() {
        let dates = ["2026-03-07", "2026-03-08", "2026-03-09"]
        var events: [FlintHistoryEvent] = []
        for (index, date) in dates.enumerated() {
            let start = ny.date(from: DateComponents(year: 2026, month: 3, day: Int(date.suffix(2))!, hour: 9))!
            let end = start.addingTimeInterval(3600)
            events += [
                FlintHistoryEvent(type: .started, session: "dst\(index)", at: start, plannedEnd: end,
                                  tier: "easy", source: "manual", name: "Focus"),
                FlintHistoryEvent(type: .completed, session: "dst\(index)", at: end),
            ]
        }
        let now = ny.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12))!
        let history = ny.date(from: DateComponents(year: 2026, month: 3, day: 1))!
        let result = summarize(events, now: now, historyStart: history)
        XCTAssertEqual(result.streak, 3)
        XCTAssertEqual(result.bestRecordedStreak, 3)
    }

    func testS16_dstFallBackConsecutiveDays() {
        let days = [31, 1, 2]
        var events: [FlintHistoryEvent] = []
        for (index, day) in days.enumerated() {
            let month = day >= 31 ? 10 : 11
            let start = ny.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
            let end = start.addingTimeInterval(3600)
            events += [
                FlintHistoryEvent(type: .started, session: "fall\(index)", at: start, plannedEnd: end,
                                  tier: "easy", source: "manual", name: "Focus"),
                FlintHistoryEvent(type: .completed, session: "fall\(index)", at: end),
            ]
        }
        let now = ny.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 12))!
        let history = ny.date(from: DateComponents(year: 2026, month: 10, day: 20))!
        let result = summarize(events, now: now, historyStart: history)
        XCTAssertEqual(result.streak, 3)
        XCTAssertEqual(result.bestRecordedStreak, 3)
    }

    /// S17 — recorded-zone day bucketing (parity with Android FocusStreakLifecycleTest).
    ///
    /// Storage: event `at` / session end are epoch milliseconds (absolute instants). Each
    /// completion is bucketed on the local day recorded in its terminal event `tz`, so moving
    /// the device cannot move a completion to a neighbouring day and extend or shorten a
    /// streak without mutating history bytes. The chart's `days` stay device-local; a recorded
    /// day ahead of device today clamps to today so both views agree.
    func testS17_timezoneChangeKeepsRecordedDays() {
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let history = ny.date(from: DateComponents(year: 2026, month: 10, day: 1))!

        func session(id: String, year: Int, month: Int, day: Int, hour: Int) -> [FlintHistoryEvent] {
            let start = ny.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
            let end = start.addingTimeInterval(3600)
            return [
                FlintHistoryEvent(type: .started, session: id, at: start, timeZone: ny.timeZone,
                                  plannedEnd: end, tier: "easy", source: "manual", name: "Focus"),
                FlintHistoryEvent(type: .completed, session: id, at: end, timeZone: ny.timeZone),
            ]
        }

        // Midday: NY today-completed; Tokyo sees the device date as tomorrow, so it is yesterday.
        let midday = session(id: "mid", year: 2026, month: 10, day: 28, hour: 10)
        let middayNow = ny.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 12))!
        let middayNy = summarize(midday, now: middayNow, historyStart: history, calendar: ny)
        let middayTokyo = summarize(midday, now: middayNow, historyStart: history, calendar: tokyo)
        XCTAssertEqual(middayNy.streak, 1)
        XCTAssertEqual(middayNy.bestRecordedStreak, 1)
        XCTAssertEqual(middayTokyo.streak, 1)
        XCTAssertEqual(middayTokyo.bestRecordedStreak, 1)

        // Two consecutive NY days stay consecutive even when Tokyo would merge them into one day.
        let collapse = session(id: "c1", year: 2026, month: 10, day: 27, hour: 22)
            + session(id: "c2", year: 2026, month: 10, day: 28, hour: 1)
        let collapseNow = middayNow
        let collapseNy = summarize(collapse, now: collapseNow, historyStart: history, calendar: ny)
        let collapseTokyo = summarize(collapse, now: collapseNow, historyStart: history, calendar: tokyo)
        XCTAssertEqual(collapseNy.streak, 2)
        XCTAssertEqual(collapseNy.bestRecordedStreak, 2)
        XCTAssertEqual(collapseTokyo.streak, 2)
        XCTAssertEqual(collapseTokyo.bestRecordedStreak, 2)

        // Two completions on one NY day stay one day even when Tokyo would split them in two.
        let split = session(id: "s1", year: 2026, month: 10, day: 28, hour: 1)
            + session(id: "s2", year: 2026, month: 10, day: 28, hour: 20)
        let splitNow = ny.date(from: DateComponents(year: 2026, month: 10, day: 28, hour: 21, minute: 30))!
        let splitNy = summarize(split, now: splitNow, historyStart: history, calendar: ny)
        let splitTokyo = summarize(split, now: splitNow, historyStart: history, calendar: tokyo)
        XCTAssertEqual(splitNy.streak, 1)
        XCTAssertEqual(splitNy.bestRecordedStreak, 1)
        XCTAssertEqual(splitTokyo.streak, 1)
        XCTAssertEqual(splitTokyo.bestRecordedStreak, 1)
    }

    func testS18_summaryIsDeterministicForTheSameEvents() {
        // Recomputation only; durability across a real reopen is covered by S19.
        let events = completedDays(-4, -3, -2)
        let first = summarize(events)
        let again = summarize(events)
        XCTAssertEqual(first.streak, 0)
        XCTAssertEqual(first.bestRecordedStreak, 3)
        XCTAssertEqual(first.streak, again.streak)
        XCTAssertEqual(first.bestRecordedStreak, again.bestRecordedStreak)
        XCTAssertEqual(again.sessions.filter { $0.outcome == .completed }.count, 3)
    }

    func testS19_forceStopRelaunchRebuildsStreakFromDisk() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        // Write three consecutive completed days through the production store.
        let writer = FlintHistoryStore(directory: directory, clock: { self.todayNoon }, calendar: ny)
        for event in completedDays(-3, -2, -1) {
            XCTAssertTrue(writer.append(event))
        }
        let written = writer.read().events.map(\.at)
        XCTAssertEqual(written.count, 6)

        // A fresh store over the same directory is the force-stop/relaunch path.
        let reopened = FlintHistoryStore(directory: directory, clock: { self.todayNoon }, calendar: ny)
        let snapshot = reopened.read()
        XCTAssertEqual(snapshot.events.map(\.at), written)

        let summary = FlintHistoryAggregator.summarize(snapshot, activeSessionID: nil,
                                                       now: todayNoon, calendar: ny)
        XCTAssertEqual(summary.streak, 3, "yesterday-anchored run survives the reload")
        XCTAssertEqual(summary.bestRecordedStreak, 3)
    }

    /// Acceptance matrix §B: Day 1 → Day 2 → Day 3 with a real reopen after each day.
    /// Companion: Android `FocusStreakSequentialPersistenceTest`.
    func testSequentialDay1Day2Day3SurviveEachReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }

        let early = ny.date(byAdding: .day, value: -40, to: todayNoon)!
        _ = FlintHistoryStore(directory: directory, clock: { early }, calendar: ny).read()

        for dayOffset in [-2, -1, 0] {
            let dayNow = at(dayOffset: dayOffset, hour: 12)
            let writer = FlintHistoryStore(directory: directory, clock: { dayNow }, calendar: ny)
            XCTAssertTrue(writer.append(started(dayOffset: dayOffset, id: "day\(dayOffset)")))
            XCTAssertTrue(writer.append(completed(dayOffset: dayOffset, id: "day\(dayOffset)")))

            let evening = at(dayOffset: dayOffset, hour: 18)
            let snap = FlintHistoryStore(directory: directory, clock: { evening }, calendar: ny).read()
            let expected = dayOffset + 3 // -2 → 1, -1 → 2, 0 → 3
            let summary = FlintHistoryAggregator.summarize(snap, activeSessionID: nil,
                                                           now: evening, calendar: ny)
            XCTAssertEqual(summary.streak, expected,
                           "streak after dayOffset \(dayOffset) must survive reopen")
            XCTAssertEqual(summary.bestRecordedStreak, expected)
            XCTAssertEqual(snap.events.filter { $0.type == .completed }.count, expected)
        }
    }

    func testS20_uncertainHistoryDoesNotInventStreak() {
        let started = started(dayOffset: 0, timeConfidence: .uncertain(reason: "clock_discontinuity"))
        let result = summarize([started, completed(dayOffset: 0)])
        let invented = result.streak > 0 && result.sessions.contains { $0.outcome == .completed }
        XCTAssertFalse(invented)
        XCTAssertGreaterThanOrEqual(result.bestRecordedStreak, result.streak)
    }

    func testBestNeverLessThanCurrent() {
        let result = summarize(completedDays(-2, -1, 0))
        XCTAssertGreaterThanOrEqual(result.bestRecordedStreak, result.streak)
    }

    func testPureHelpersMatchRequiredRules() {
        let days: Set<Date> = [
            ny.date(byAdding: .day, value: -2, to: today)!,
            ny.date(byAdding: .day, value: -1, to: today)!,
            today,
        ]
        XCTAssertEqual(FlintHistoryAggregator.currentStreak(completedDays: days, today: today,
                                                            historyStart: historyStart, calendar: ny), 3)
        XCTAssertEqual(FlintHistoryAggregator.currentStreak(completedDays: days.subtracting([today]), today: today,
                                                            historyStart: historyStart, calendar: ny), 2)
        XCTAssertEqual(FlintHistoryAggregator.currentStreak(
            completedDays: [ny.date(byAdding: .day, value: -3, to: today)!],
            today: today, historyStart: historyStart, calendar: ny), 0)
        XCTAssertEqual(FlintHistoryAggregator.bestRecordedStreak(completedDays: days,
                                                                historyStart: historyStart, calendar: ny), 3)
        XCTAssertEqual(FlintHistoryAggregator.rolling30DayBestStreak(completedDays: days, today: today,
                                                                    historyStart: historyStart, calendar: ny), 3)
    }
    /// Day -29 is the oldest rolling day; -30 and older remain in lifetime best.
    func testH29_day29IsInsideRollingWindowButLifetimeBestRemains() {
        let days = Set((-30...0).map { ny.date(byAdding: .day, value: $0, to: today)! })
        let older = ny.date(byAdding: .day, value: -31, to: today)!
        let windowStart = ny.date(byAdding: .day, value: -29, to: today)!
        XCTAssertEqual(FlintHistoryAggregator.streakWindowStart(today: today, calendar: ny), .some(windowStart))
        XCTAssertEqual(FlintHistoryAggregator.effectiveStreakHistoryStart(
            historyStart: historyStart, today: today, calendar: ny), .some(windowStart))
        XCTAssertEqual(FlintHistoryAggregator.currentStreak(completedDays: days.union([older]), today: today,
                                                             historyStart: historyStart, calendar: ny), 32)
        XCTAssertEqual(FlintHistoryAggregator.rolling30DayBestStreak(completedDays: days.union([older]), today: today,
                                                                     historyStart: historyStart, calendar: ny), 30)
        XCTAssertEqual(FlintHistoryAggregator.bestRecordedStreak(completedDays: days.union([older]),
                                                                 historyStart: historyStart, calendar: ny), 32)
        XCTAssertEqual(FlintHistoryAggregator.rolling30DayBestStreak(
            completedDays: [ny.date(byAdding: .day, value: -30, to: today)!],
            today: today, historyStart: historyStart, calendar: ny), 0)
        XCTAssertEqual(FlintHistoryAggregator.rolling30DayBestStreak(
            completedDays: [older], today: today, historyStart: historyStart, calendar: ny), 0)
        XCTAssertEqual(FlintHistoryAggregator.bestRecordedStreak(
            completedDays: [ny.date(byAdding: .day, value: -30, to: today)!],
            historyStart: historyStart, calendar: ny), 1)
    }

    /// Rolling projection caps at 30 while current and lifetime best keep the full run.
    func testH31_lifetimeBestRetainsHistoryWhileRollingBestCapsAtThirtyDays() {
        let oldHistory = ny.date(byAdding: .day, value: -60, to: today)!
        let events = Array(-31...0).flatMap { completedDays($0) }
        let result = summarize(events, historyStart: oldHistory)
        XCTAssertEqual(result.streak, 32)
        XCTAssertEqual(result.bestRecordedStreak, 32)
        XCTAssertEqual(result.rolling30DayBestStreak, 30)
        XCTAssertEqual(result.sessions.filter { $0.outcome == .completed }.count, 32)
    }

    /// The rolling start is computed in the current zone, so rebucketing can cross the boundary.
    func testH30_timezoneChangeMovesCompletionAcrossWindowBoundary() {
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let start = ny.date(from: DateComponents(year: 2026, month: 9, day: 29, hour: 1))!
        let end = start.addingTimeInterval(3600)
        let events = [
            FlintHistoryEvent(type: .started, session: "boundary", at: start, plannedEnd: end,
                              tier: "easy", source: "manual", name: "Focus"),
            FlintHistoryEvent(type: .completed, session: "boundary", at: end),
        ]
        let oldHistory = ny.date(from: DateComponents(year: 2026, month: 8, day: 1))!
        let inNy = summarize(events, historyStart: oldHistory, calendar: ny)
        let inTokyo = summarize(events, historyStart: oldHistory, calendar: tokyo)
        XCTAssertEqual(inNy.bestRecordedStreak, 1) // NY 09-29 is today-29.
        XCTAssertEqual(inNy.rolling30DayBestStreak, 1)
        XCTAssertEqual(inTokyo.bestRecordedStreak, 1) // Tokyo 09-29 is today-30 there; lifetime keeps it.
        XCTAssertEqual(inTokyo.rolling30DayBestStreak, 0)
    }

    /// Calendar-day addition keeps all 30 local days across the 2026-11-01 fall-back.
    func testH30_dstFallBackDayStaysInsideThirtyLocalDays() {
        let fallToday = ny.date(from: DateComponents(year: 2026, month: 11, day: 2))!
        let history = ny.date(byAdding: .day, value: -60, to: fallToday)!
        var events: [FlintHistoryEvent] = []
        for index in 0..<30 {
            let day = ny.date(byAdding: .day, value: index - 29, to: fallToday)!
            let start = ny.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
            let end = ny.date(bySettingHour: 10, minute: 0, second: 0, of: day)!
            let id = "fall-window-\(index)"
            events += [
                FlintHistoryEvent(type: .started, session: id, at: start, plannedEnd: end,
                                  tier: "easy", source: "manual", name: "Focus"),
                FlintHistoryEvent(type: .completed, session: id, at: end),
            ]
        }
        let now = ny.date(bySettingHour: 12, minute: 0, second: 0, of: fallToday)!
        let result = FlintHistoryAggregator.summarize(
            .init(events: events, historyStart: history, availability: .value),
            activeSessionID: nil, now: now, calendar: ny)
        XCTAssertEqual(result.streak, 30)
        XCTAssertEqual(result.bestRecordedStreak, 30)
        XCTAssertEqual(result.rolling30DayBestStreak, 30)
    }

    /// PR-head recorded-zone rule: exactly one day ahead is the ahead-zone anchor and credits;
    /// anything further ahead is corrupt and cannot extend either run.
    func testH30_recordedTomorrowAnchorsButFurtherFutureDoesNotCredit() {
        let oldHistory = ny.date(byAdding: .day, value: -60, to: today)!
        let ahead = summarize(completedDays(1), historyStart: oldHistory)
        XCTAssertEqual(ahead.sessions.single.outcome, .completed)
        XCTAssertEqual(ahead.streak, 1)
        XCTAssertEqual(ahead.bestRecordedStreak, 1)
        XCTAssertEqual(ahead.rolling30DayBestStreak, 1)

        let corrupt = summarize(completedDays(2), historyStart: oldHistory)
        XCTAssertEqual(corrupt.sessions.single.outcome, .completed)
        XCTAssertEqual(corrupt.streak, 0)
        XCTAssertEqual(corrupt.bestRecordedStreak, 0)
    }

    /// The ahead-zone anchor consumes one of the 30 creditable days; it cannot add a 31st.
    func testH31_recordedTomorrowAnchorStillCapsAtThirtyDays() {
        let oldHistory = ny.date(byAdding: .day, value: -60, to: today)!
        var events: [FlintHistoryEvent] = []
        for offset in -29...0 {
            let id = "cap-\(offset)"
            let start = at(dayOffset: offset, hour: 9)
            let end = at(dayOffset: offset, hour: 10)
            events.append(FlintHistoryEvent(
                type: .started, session: id, at: start, plannedEnd: start.addingTimeInterval(3600),
                tier: "easy", source: "manual", name: "Focus", timeZone: ny))
            events.append(FlintHistoryEvent(
                type: .completed, session: id, at: end, timeZone: ny))
        }
        let aheadID = "ahead-zone-anchor"
        let aheadStart = at(dayOffset: 1, hour: 9)
        let aheadEnd = at(dayOffset: 1, hour: 10)
        events.append(FlintHistoryEvent(
            type: .started, session: aheadID, at: aheadStart,
            plannedEnd: aheadStart.addingTimeInterval(3600),
            tier: "easy", source: "manual", name: "Focus", timeZone: ny))
        events.append(FlintHistoryEvent(
            type: .completed, session: aheadID, at: aheadEnd, timeZone: ny))

        let result = summarize(events, historyStart: oldHistory)
        XCTAssertEqual(result.streak, 31)
        XCTAssertEqual(result.bestRecordedStreak, 31)
        XCTAssertEqual(result.rolling30DayBestStreak, 30)
    }

    /// Out-of-range stamps are rejected before they can be bucketed into the window.
    func testH30_malformedTimestampsDoNotCredit() {
        var start = FlintHistoryEvent(type: .started, session: "bad", at: todayNoon,
                                      plannedEnd: todayNoon.addingTimeInterval(3600),
                                      tier: "easy", source: "manual", name: "Focus")
        start.at = Int64.max
        start.plannedEnd = Int64.max
        var terminal = FlintHistoryEvent(type: .completed, session: "bad", at: todayNoon)
        terminal.at = Int64.max
        let result = summarize([start, terminal], historyStart: ny.date(byAdding: .day, value: -60, to: today)!)
        XCTAssertFalse(result.sessions.contains { $0.outcome == .completed })
        XCTAssertEqual(result.streak, 0)
        XCTAssertEqual(result.bestRecordedStreak, 0)
    }

    /// A reopened store re-derives the 30-day window without pruning the 31st retained day.
    func testH30_windowSurvivesReopenWithoutPruningOlderDays() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldClock = ny.date(byAdding: .day, value: -60, to: todayNoon)!
        _ = FlintHistoryStore(directory: directory, clock: { oldClock }, calendar: ny).read()

        for dayOffset in -30...0 {
            let dayNow = at(dayOffset: dayOffset, hour: 12)
            let writer = FlintHistoryStore(directory: directory, clock: { dayNow }, calendar: ny)
            XCTAssertTrue(writer.append(started(dayOffset: dayOffset, id: "window\(dayOffset)")))
            XCTAssertTrue(writer.append(completed(dayOffset: dayOffset, id: "window\(dayOffset)")))
        }

        let snapshot = FlintHistoryStore(directory: directory, clock: { self.todayNoon }, calendar: ny).read()
        let summary = FlintHistoryAggregator.summarize(snapshot, activeSessionID: nil,
                                                       now: todayNoon, calendar: ny)
        XCTAssertEqual(summary.streak, 31)
        XCTAssertEqual(summary.bestRecordedStreak, 31)
        XCTAssertEqual(summary.rolling30DayBestStreak, 30)
        XCTAssertEqual(snapshot.events.filter { $0.type == .completed }.count, 31)
    }

}

private extension Array {
    var single: Element {
        precondition(count == 1)
        return self[0]
    }
}
