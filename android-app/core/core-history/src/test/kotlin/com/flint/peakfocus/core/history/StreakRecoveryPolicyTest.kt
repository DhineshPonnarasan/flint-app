package com.flint.peakfocus.core.history

import java.time.LocalDate
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pure policy vectors; the durable workflow itself is covered by StreakRecoveryWorkflowTest. */
class StreakRecoveryPolicyTest {
    private val zone = ZoneId.of("UTC")
    private val today = LocalDate.of(2026, 10, 28)
    private val missed = today.minusDays(1)
    private val prior = today.minusDays(2)
    private val historyStart = prior.minusDays(10)
    private val packages = listOf("com.instagram.android")
    private val fingerprint = StreakRecoveryProtection.fingerprint(packages, false)

    private fun at(day: LocalDate, hour: Int = 10): Long =
        day.atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()

    private fun session(
        id: String,
        day: LocalDate,
        minutes: Int,
        grant: String? = null,
    ): Pair<FocusSession, List<HistoryEvent>> {
        val start = at(day, 9)
        val end = start + minutes * 60_000L
        val focus = FocusSession(
            id = id, name = "Focus", start = start, end = end, plannedEnd = end,
            outcome = SessionOutcome.COMPLETED, inferred = false,
            intervals = listOf(FocusInterval(start, end)), breaks = null,
            opensIntercepted = null, terminalRecorded = true,
        )
        val events = listOf(
            HistoryEvent(
                id = "start-$id", type = "started", session = id, at = start, tz = zone.id,
                plannedEnd = end, tier = "easy", source = "manual", name = "Focus", grant = grant,
            ),
            HistoryEvent(id = "end-$id", type = "completed", session = id, at = end, tz = zone.id),
        )
        return focus to events
    }

    private fun eligible(vararg sessions: FocusSession): StreakRecoveryPolicy.Challenge {
        val result = StreakRecoveryPolicy.evaluate(
            sessions.toList(), emptyList(), at(today, 18), zone, historyStart, readable = true,
        )
        return (result as StreakRecoveryPolicy.Eligibility.Offer).challenge
    }

    @Test fun requiredMinutesVectorsAndCooldownBoundary() {
        assertEquals(25, StreakRecoveryPolicy.requiredMinutes(15))
        assertEquals(40, StreakRecoveryPolicy.requiredMinutes(30))
        assertEquals(65, StreakRecoveryPolicy.requiredMinutes(50))
        assertEquals(115, StreakRecoveryPolicy.requiredMinutes(90))
        assertEquals(150, StreakRecoveryPolicy.requiredMinutes(120))
        assertEquals(25 * 60_000L, StreakRecoveryPolicy.requiredFocusedMs(15))

        val granted = at(today, 12)
        val recovery = HistoryEvent(
            id = "old-recovery", type = StreakRecoveryPolicy.WIRE_TYPE, session = "old-recovery",
            at = granted, tz = zone.id, breakEnd = at(missed, 0), reason = StreakRecoveryPolicy.REASON,
            originRoute = StreakRecoveryPolicy.ORIGIN, grant = "old-recovery",
        )
        assertFalse(StreakRecoveryPolicy.tokenAvailable(listOf(recovery), granted + StreakRecoveryPolicy.COOLDOWN_MS - 1))
        assertTrue(StreakRecoveryPolicy.tokenAvailable(listOf(recovery), granted + StreakRecoveryPolicy.COOLDOWN_MS))
        assertEquals(granted + StreakRecoveryPolicy.COOLDOWN_MS, StreakRecoveryPolicy.nextTokenAvailableAt(listOf(recovery)))
    }

    @Test fun evaluateOffersOnlyOneMissWithPriorStreak() {
        val priorSession = session("prior", prior, 30).first
        val offer = eligible(priorSession)
        assertEquals(missed, offer.missedDay)
        assertEquals(today, offer.recoveryDay)
        assertEquals(30, offer.baselineMinutes)
        assertEquals(40, offer.requiredMinutes)

        val missedSession = session("missed", missed, 20).first
        val withMissCompleted = StreakRecoveryPolicy.evaluate(
            listOf(priorSession, missedSession), emptyList(), at(today, 18), zone, historyStart, true,
        )
        assertEquals("no_missed_day", (withMissCompleted as StreakRecoveryPolicy.Eligibility.Unavailable).reason)

        val noPrior = StreakRecoveryPolicy.evaluate(
            listOf(session("other", prior.minusDays(2), 30).first),
            emptyList(), at(today, 18), zone, historyStart, true,
        )
        assertEquals("no_prior_streak", (noPrior as StreakRecoveryPolicy.Eligibility.Unavailable).reason)

        val beforeStart = StreakRecoveryPolicy.evaluate(
            listOf(priorSession), emptyList(), at(today, 18), zone, today, true,
        )
        assertEquals("before_history_start", (beforeStart as StreakRecoveryPolicy.Eligibility.Unavailable).reason)

        val unreadable = StreakRecoveryPolicy.evaluate(
            listOf(priorSession), emptyList(), at(today, 18), zone, historyStart, false,
        )
        assertEquals("history_unreadable", (unreadable as StreakRecoveryPolicy.Eligibility.Unavailable).reason)
    }

    @Test fun recoveredDayAndCooldownBlockAnotherOffer() {
        val challenge = eligible(session("prior", prior, 30).first)
        val recovery = StreakRecoveryPolicy.buildRecoveryEvent(
            challenge, emptyList(), at(today, 12), zone, recoveryId = "already", events = emptyList(),
        )
        val afterRecovery = StreakRecoveryPolicy.evaluate(
            listOf(session("prior", prior, 30).first), listOf(recovery),
            at(today, 18), zone, historyStart, true,
        )
        assertEquals("already_recovered", (afterRecovery as StreakRecoveryPolicy.Eligibility.Unavailable).reason)

        // A different missed day plus a recent successful commit still blocks on the 30-day token.
        val recentOtherRecovery = HistoryEvent(
            id = "recent-other", type = StreakRecoveryPolicy.WIRE_TYPE, session = "recent-other",
            at = at(today.minusDays(5), 12), tz = zone.id,
            breakEnd = at(prior.minusDays(1), 0), reason = StreakRecoveryPolicy.REASON,
            originRoute = StreakRecoveryPolicy.ORIGIN, grant = "recent-other",
        )
        val cooled = StreakRecoveryPolicy.evaluate(
            listOf(session("prior", prior, 30).first), listOf(recentOtherRecovery),
            at(today, 18), zone, historyStart, true,
        )
        assertEquals("token_cooldown", (cooled as StreakRecoveryPolicy.Eligibility.Unavailable).reason)
    }

    @Test fun qualifiedProgressIgnoresUnmatchedGrants() {
        val qualified = session("qualified", today, 10, grant = fingerprint)
        val substituted = session(
            "substituted", today, 20,
            grant = StreakRecoveryProtection.fingerprint(listOf("com.android.calendar"), false),
        )
        val sessions = listOf(qualified.first, substituted.first)
        val events = qualified.second + substituted.second
        val challenge = StreakRecoveryPolicy.Challenge(missed, today, 30, 40, 40 * 60_000L)

        assertEquals(30 * 60_000L, StreakRecoveryPolicy.progressMs(sessions, challenge, zone))
        assertEquals(10 * 60_000L, StreakRecoveryPolicy.progressMs(sessions, challenge, zone, events, fingerprint))
        assertFalse(StreakRecoveryPolicy.isSatisfied(sessions, challenge, zone, events, fingerprint))
    }

    @Test fun builtRecoveryEventIsWellFormedAndBridgesContinuity() {
        val priorSession = session("prior", prior, 30).first
        val challenge = eligible(priorSession)
        val qualified = session("qualified", today, 15, grant = fingerprint)
        val event = StreakRecoveryPolicy.buildRecoveryEvent(
            challenge, listOf(priorSession, qualified.first), at(today, 18), zone,
            recoveryId = "bridge", events = qualified.second, fingerprint = fingerprint,
        )

        assertTrue(StreakRecoveryPolicy.isWellFormedRecovery(event))
        assertEquals(listOf("qualified"), event.sessions)
        assertEquals(missed, StreakRecoveryPolicy.date(event.breakEnd!!, zone))
        val recovered = StreakRecoveryPolicy.recoveredDays(listOf(event), zone, historyStart)
        assertEquals(setOf(missed), recovered)
        assertEquals(
            setOf(prior, missed, today),
            StreakRecoveryPolicy.streakDays(setOf(prior, today), recovered),
        )
    }
}
