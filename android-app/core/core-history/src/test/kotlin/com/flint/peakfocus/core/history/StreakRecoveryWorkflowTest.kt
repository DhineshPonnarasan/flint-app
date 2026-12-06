package com.flint.peakfocus.core.history

import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.io.path.createTempDirectory
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Deterministic end-to-end workflow over the real history store and guard sidecar:
 * eligibility -> durable freeze -> qualified focus -> commit -> continuity -> persistence ->
 * no second recovery. No protection is disabled and no session is fabricated.
 */
class StreakRecoveryWorkflowTest {
    private val zone = ZoneId.of("America/New_York")
    private val today = LocalDate.of(2026, 10, 28)
    private val missed = today.minusDays(1)
    private val prior = today.minusDays(2)
    private val packages = listOf("com.instagram.android")
    private val fingerprint = StreakRecoveryProtection.fingerprint(packages, false)

    private class MutableClock(var nowMs: Long, private val zone: ZoneId) : Clock() {
        override fun instant(): Instant = Instant.ofEpochMilli(nowMs)
        override fun getZone(): ZoneId = zone
        override fun withZone(zone: ZoneId): Clock = this
    }

    private fun at(day: LocalDate, hour: Int = 10): Long =
        day.atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()

    private fun open(directory: java.io.File, clock: MutableClock): FocusHistoryStore =
        FocusHistoryStore(directory, clock, zone = { zone })

    private suspend fun seedCompleted(
        store: FocusHistoryStore,
        id: String,
        day: LocalDate,
        minutes: Int,
        grant: String? = null,
    ) {
        val start = at(day, 9)
        val end = start + minutes * 60_000L
        assertTrue(store.append(HistoryEvent(
            id = "start-$id", type = "started", session = id, at = start, tz = zone.id,
            plannedEnd = end, tier = "easy", source = "manual", name = "Focus", grant = grant,
        )))
        assertTrue(store.append(HistoryEvent(
            id = "end-$id", type = "completed", session = id, at = end, tz = zone.id,
        )))
    }

    private suspend fun prepare(): Pair<FocusHistoryStore, MutableClock> {
        val clock = MutableClock(at(today.minusDays(40), 9), zone)
        val store = open(createTempDirectory("flint-workflow").toFile(), clock)
        store.load() // writes historyStart; the test clock then advances to the recovery day
        clock.nowMs = at(today, 18)
        seedCompleted(store, "prior", prior, 5)
        return store to clock
    }

    private fun sessions(store: FocusHistoryStore): List<FocusSession> =
        FocusHistoryAggregator.sessions(store.snapshots.value.events, store.millis(), emptySet())

    private fun offer(store: FocusHistoryStore): StreakRecoveryPolicy.Challenge {
        val snapshot = store.snapshots.value
        val eligibility = StreakRecoveryPolicy.evaluate(
            sessions(store), snapshot.events, store.millis(), zone,
            Instant.ofEpochMilli(snapshot.historyStart).atZone(zone).toLocalDate(), readable = snapshot.readable,
        )
        return (eligibility as StreakRecoveryPolicy.Eligibility.Offer).challenge
    }

    private fun recoveryCount(store: FocusHistoryStore): Int =
        store.snapshots.value.events.count(StreakRecoveryPolicy::isWellFormedRecovery)

    @Test fun fullWorkflowCommitsOnceAndSurvivesRestart() = runBlocking {
        val (store, clock) = prepare()
        val challenge = offer(store)
        // A 5-minute prior session bounds the challenge at 15 minutes (the device-test fixture).
        assertEquals(5, challenge.baselineMinutes)
        assertEquals(15, challenge.requiredMinutes)
        assertEquals(0L, StreakRecoveryPolicy.progressMs(sessions(store), challenge, zone))

        val guard = RecoveryChallengeGuardStore(store.directory)
        val bound = guard.ensureFrozen(packages, false, today, missed, at(today, 8))
        assertNotNull(bound)
        guard.noteWatchStarted()
        assertTrue(guard.isEnforcementIntact())
        assertEquals(fingerprint, bound!!.fingerprint)

        seedCompleted(store, "qualifying", today, 15, grant = bound.fingerprint)
        val snapshot = store.snapshots.value
        assertTrue(StreakRecoveryPolicy.isSatisfied(sessions(store), challenge, zone, snapshot.events, bound.fingerprint))

        val result = StreakRecoveryCommitter.tryCommit(
            store, zone = zone, recoveryId = "workflow-rec-1",
            protection = guard.current(), protectionActive = guard.isEnforcementIntact(),
        )
        val success = result as StreakRecoveryCommitter.Result.Success
        assertEquals(missed, StreakRecoveryPolicy.date(success.event.breakEnd!!, zone))
        assertEquals(listOf("qualifying"), success.event.sessions)
        assertEquals(1, recoveryCount(store))

        val summary = FocusHistoryAggregator.summarize(store.snapshots.value, store.millis(), zone, emptySet())
        assertEquals(3, summary.streak)
        val bridged = summary.days.first { it.date == missed }
        assertTrue(bridged.recovered)
        assertEquals(0, bridged.completed) // continuity is a bridge, not a fake completed session

        val reopened = open(store.directory, clock)
        reopened.load()
        assertEquals(1, recoveryCount(reopened))
        val persisted = FocusHistoryAggregator.summarize(reopened.snapshots.value, reopened.millis(), zone, emptySet())
        assertEquals(3, persisted.streak)

        val second = StreakRecoveryCommitter.tryCommit(
            reopened, zone = zone, recoveryId = "workflow-rec-2",
            protection = guard.current(), protectionActive = guard.isEnforcementIntact(),
        )
        assertEquals(
            "already_recovered",
            (second as StreakRecoveryCommitter.Result.Rejected).reason,
        )
        assertEquals(1, recoveryCount(reopened))
        assertFalse(StreakRecoveryPolicy.tokenAvailable(reopened.snapshots.value.events, reopened.millis()))
    }

    @Test fun enforcementBreakAfterQualifyingFocusBlocksCommit() = runBlocking {
        val (store, _) = prepare()
        val challenge = offer(store)
        val guard = RecoveryChallengeGuardStore(store.directory)
        val bound = guard.ensureFrozen(packages, false, today, missed, at(today, 8))!!
        guard.noteWatchStarted()
        seedCompleted(store, "qualifying", today, 15, grant = bound.fingerprint)
        assertTrue(StreakRecoveryPolicy.isSatisfied(
            sessions(store), challenge, zone, store.snapshots.value.events, bound.fingerprint,
        ))

        guard.markEnforcementBroken()
        assertFalse(guard.isEnforcementIntact())
        val result = StreakRecoveryCommitter.tryCommit(
            store, zone = zone, protection = guard.current(),
            protectionActive = guard.isEnforcementIntact(),
        )
        assertEquals(
            "protection_inactive",
            (result as StreakRecoveryCommitter.Result.Rejected).reason,
        )
        assertEquals(0, recoveryCount(store))
        assertTrue(StreakRecoveryPolicy.tokenAvailable(store.snapshots.value.events, store.millis()))
    }

    @Test fun substitutedProtectionNeverQualifiesEvenForFullDuration() = runBlocking {
        val (store, _) = prepare()
        val challenge = offer(store)
        val guard = RecoveryChallengeGuardStore(store.directory)
        val bound = guard.ensureFrozen(packages, false, today, missed, at(today, 8))!!
        guard.noteWatchStarted()
        val substitutedFingerprint = StreakRecoveryProtection.fingerprint(
            listOf("com.google.android.calendar"), false,
        )
        seedCompleted(store, "substituted", today, 15, grant = substitutedFingerprint)

        assertFalse(StreakRecoveryPolicy.isSatisfied(
            sessions(store), challenge, zone, store.snapshots.value.events, bound.fingerprint,
        ))
        val result = StreakRecoveryCommitter.tryCommit(
            store, zone = zone, protection = guard.current(),
            protectionActive = guard.isEnforcementIntact(),
        )
        assertEquals(
            "insufficient_duration",
            (result as StreakRecoveryCommitter.Result.Rejected).reason,
        )
        assertEquals(0, recoveryCount(store))
    }
}
