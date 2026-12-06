import Foundation

/// Domain owner for conditional free streak recovery (policy v1).
/// Pure functions — UI must not invent eligibility.
/// Spec: `docs/research/streak-recovery/recovery-policy-spec.md`
public enum StreakRecoveryPolicy {
    public static let policyVersion = "v1"
    public static let wireType = "streak_recovered"
    public static let reason = "policy:v1"
    public static let origin = "streak_recovery"
    public static let cooldownMs: Int64 = 30 * 24 * 60 * 60 * 1000
    public static let defaultBaselineMinutes = 30

    public struct Challenge: Equatable, Sendable {
        public var missedDay: Date
        public var recoveryDay: Date
        public var baselineMinutes: Int
        public var requiredMinutes: Int
        public var requiredFocusedMs: Int64
    }

    public enum Eligibility: Equatable, Sendable {
        case offer(Challenge)
        case unavailable(reason: String)
    }

    public static func roundToFive(_ value: Double) -> Int {
        Int((value / 5.0).rounded()) * 5
    }

    public static func extraMinutes(baselineMinutes: Int) -> Int {
        let raw = roundToFive(0.30 * Double(max(0, baselineMinutes)))
        return min(30, max(10, raw))
    }

    public static func requiredMinutes(baselineMinutes: Int) -> Int {
        let baseline = max(1, baselineMinutes)
        return baseline + extraMinutes(baselineMinutes: baseline)
    }

    public static func requiredFocusedMs(baselineMinutes: Int) -> Int64 {
        Int64(requiredMinutes(baselineMinutes: baselineMinutes)) * 60_000
    }

    /// Only policy-shaped recovery bridges count toward continuity / token state.
    public static func isWellFormedRecovery(_ event: FlintHistoryEvent) -> Bool {
        guard event.type == .streakRecovered || event.type.wireName == wireType else { return false }
        return event.breakEnd != nil &&
            event.reason == reason &&
            event.originRoute == origin &&
            !event.id.isEmpty
    }

    public static func recoveredDays(events: [FlintHistoryEvent], historyStart: Date?,
                                     calendar: Calendar) -> Set<Date> {
        guard let historyStart else { return [] }
        return Set(events.compactMap { event -> Date? in
            guard isWellFormedRecovery(event), let breakEnd = event.breakEnd else { return nil }
            let day = calendar.startOfDay(for: FlintHistoryEvent.date(breakEnd))
            return day >= historyStart ? day : nil
        })
    }

    public static func completedDays(sessions: [FlintHistorySessionSummary],
                                     calendar: Calendar) -> Set<Date> {
        Set(sessions.filter { $0.outcome == .completed }.map { calendar.startOfDay(for: $0.endedAt) })
    }

    public static func streakDays(completed: Set<Date>, recovered: Set<Date>) -> Set<Date> {
        completed.union(recovered)
    }

    public static func lastSuccessfulRecoveryAt(events: [FlintHistoryEvent]) -> Int64? {
        events.filter(isWellFormedRecovery).map(\.at).max()
    }

    public static func tokenAvailable(events: [FlintHistoryEvent], nowMs: Int64) -> Bool {
        guard let last = lastSuccessfulRecoveryAt(events: events) else { return true }
        return nowMs - last >= cooldownMs
    }

    /// Exact instant the free recovery allowance returns after a successful commit.
    /// Boundary is last success + `cooldownMs` wall-clock milliseconds (30 × 24h).
    public static func nextTokenAvailableAt(events: [FlintHistoryEvent]) -> Int64? {
        guard let last = lastSuccessfulRecoveryAt(events: events) else { return nil }
        let next = last &+ cooldownMs
        return next >= last ? next : nil
    }

    /// Baseline = longest completed-session **wall span** (endedAt − startedAt, minutes) on [day].
    /// Intentional parity with Android: progress uses net focusedSeconds; baseline uses wall span
    /// as the committed session length. Session summaries do not retain plannedEnd.
    public static func baselineMinutes(for day: Date, sessions: [FlintHistorySessionSummary],
                                       calendar: Calendar,
                                       fallback: Int = defaultBaselineMinutes) -> Int {
        let lengths = sessions.filter {
            $0.outcome == .completed && calendar.isDate($0.endedAt, inSameDayAs: day)
        }.map { max(1, Int(($0.endedAt.timeIntervalSince1970 - $0.startedAt.timeIntervalSince1970) / 60)) }
        return lengths.max() ?? fallback
    }

    /// Progress uses net focusedSeconds (breaks/passes removed), matching Insights aggregation.
    public static func focusedMs(on day: Date, sessions: [FlintHistorySessionSummary],
                                 calendar: Calendar) -> Int64 {
        sessions.filter {
            $0.outcome == .completed && calendar.isDate($0.endedAt, inSameDayAs: day)
        }.reduce(0) { partial, session in
            partial + Int64(max(0, session.focusedSeconds) * 1000)
        }
    }

    public static func evaluate(sessions: [FlintHistorySessionSummary],
                                events: [FlintHistoryEvent],
                                now: Date,
                                calendar: Calendar,
                                historyStart: Date?,
                                readable: Bool) -> Eligibility {
        guard readable else { return .unavailable(reason: "history_unreadable") }
        guard let historyStart else { return .unavailable(reason: "before_history_start") }
        let today = calendar.startOfDay(for: now)
        guard let missed = calendar.date(byAdding: .day, value: -1, to: today) else {
            return .unavailable(reason: "calendar_error")
        }
        if missed < historyStart { return .unavailable(reason: "before_history_start") }
        let completed = completedDays(sessions: sessions, calendar: calendar)
        let recovered = recoveredDays(events: events, historyStart: historyStart, calendar: calendar)
        if recovered.contains(missed) { return .unavailable(reason: "already_recovered") }
        if completed.contains(missed) { return .unavailable(reason: "no_missed_day") }
        guard let prior = calendar.date(byAdding: .day, value: -1, to: missed) else {
            return .unavailable(reason: "calendar_error")
        }
        let bearing = streakDays(completed: completed, recovered: recovered)
        if prior < historyStart || !bearing.contains(prior) {
            return .unavailable(reason: "no_prior_streak")
        }
        let nowMs = Int64(now.timeIntervalSince1970 * 1000)
        if !tokenAvailable(events: events, nowMs: nowMs) {
            return .unavailable(reason: "token_cooldown")
        }
        let baseline = baselineMinutes(for: prior, sessions: sessions, calendar: calendar)
        let required = requiredMinutes(baselineMinutes: baseline)
        return .offer(Challenge(
            missedDay: missed,
            recoveryDay: today,
            baselineMinutes: baseline,
            requiredMinutes: required,
            requiredFocusedMs: Int64(required) * 60_000,
        ))
    }

    public static func isSatisfied(sessions: [FlintHistorySessionSummary], challenge: Challenge,
                                   calendar: Calendar) -> Bool {
        focusedMs(on: challenge.recoveryDay, sessions: sessions, calendar: calendar)
            >= challenge.requiredFocusedMs
    }

    public static func isSatisfied(
        sessions: [FlintHistorySessionSummary],
        challenge: Challenge,
        calendar: Calendar,
        events: [FlintHistoryEvent],
        fingerprint: String,
        extraQualifiedIds: Set<String> = []
    ) -> Bool {
        StreakRecoveryProtection.focusedMs(
            on: challenge.recoveryDay,
            sessions: sessions,
            calendar: calendar,
            events: events,
            fingerprint: fingerprint,
            extraQualifiedIds: extraQualifiedIds
        ) >= challenge.requiredFocusedMs
    }

    public static func buildRecoveryEvent(challenge: Challenge,
                                          sessions: [FlintHistorySessionSummary],
                                          now: Date,
                                          calendar: Calendar,
                                          timeZone: TimeZone,
                                          recoveryId: String = UUID().uuidString,
                                          events: [FlintHistoryEvent] = [],
                                          fingerprint: String? = nil,
                                          extraQualifiedIds: Set<String> = []) -> FlintHistoryEvent {
        let contributors: [String]
        if let fingerprint, !fingerprint.isEmpty {
            let qualified = StreakRecoveryProtection.qualifyingSessionIds(
                events: events, fingerprint: fingerprint, extra: extraQualifiedIds)
            contributors = sessions.filter {
                $0.outcome == .completed &&
                    qualified.contains($0.id) &&
                    calendar.isDate($0.endedAt, inSameDayAs: challenge.recoveryDay)
            }.map(\.id)
        } else {
            contributors = sessions.filter {
                $0.outcome == .completed && calendar.isDate($0.endedAt, inSameDayAs: challenge.recoveryDay)
            }.map(\.id)
        }
        return FlintHistoryEvent(
            type: .streakRecovered,
            session: recoveryId,
            at: now,
            id: recoveryId,
            timeZone: timeZone,
            plannedEnd: Date(timeIntervalSince1970: TimeInterval(challenge.requiredFocusedMs) / 1000),
            source: fingerprint,
            name: "Streak recovery",
            breakEnd: challenge.missedDay,
            reason: reason,
            originRoute: origin,
            grant: recoveryId,
            sessions: contributors,
            recoveryEnd: Date(timeIntervalSince1970: TimeInterval(challenge.baselineMinutes * 60)),
            timeConfidence: .certain
        )
    }
}
