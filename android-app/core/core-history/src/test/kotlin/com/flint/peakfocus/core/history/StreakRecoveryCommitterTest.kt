package com.flint.peakfocus.core.history

import java.io.File
import java.time.Clock
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import kotlin.io.path.createTempDirectory
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StreakRecoveryCommitterTest {
    private val zone = ZoneId.of("America/New_York")
    private val today = LocalDate.of(2026, 10, 28)
    private val packages = listOf("com.instagram.android")
    private val fingerprint = StreakRecoveryProtection.fingerprint(packages, false)

    private fun at(day: LocalDate, hour: Int = 10): Long =
        day.atTime(hour, 0).atZone(zone).toInstant().toEpochMilli()

    private fun protection(day: LocalDate = today) = StreakRecoveryProtection.bind(
        packages, false, day, day.minusDays(1), at(day),
    )!!

    private class MutableClock(var nowMs: Long, private val zone: ZoneId) : Clock() {
        override fun instant(): Instant = Instant.ofEpochMilli(nowMs)
        override fun getZone(): ZoneId = zone
        override fun withZone(zone: ZoneId): Clock = this
    }

    private fun openStore(clock: MutableClock): FocusHistoryStore {
        val dir = createTempDirectory("flint-recovery").toFile()
        return FocusHistoryStore(directory = dir, clock = clock, zone = { zone })
    }

    private suspend fun seedCompleted(
        store: FocusHistoryStore,
        id: String,
        day: LocalDate,
        minutes: Int,
        grant: String? = null,
    ) {
        val start = at(day, 9)
        val end = start + minutes * 60_000L
        assertTrue(
            store.append(
                HistoryEvent(
                    id = "start-$id", type = "started", session = id, at = start, tz = zone.id,
                    plannedEnd = end, tier = "easy", source = "manual", name = "Focus",
                    grant = grant,
                ),
            ),
        )
        assertTrue(
            store.append(
                HistoryEvent(
                    id = "end-$id", type = "completed", session = id, at = end, tz = zone.id,
                ),
            ),
        )
    }

    @Test fun durableSuccessConsumesTokenOnce() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        seedCompleted(store, "b", today, 40, grant = fingerprint)

        val first = StreakRecoveryCommitter.tryCommit(
            store, zone = zone, recoveryId = "rec-1", protection = protection(),
        )
        assertTrue("expected success, got $first", first is StreakRecoveryCommitter.Result.Success)
        assertTrue(store.snapshots.value.events.any { it.type == "streak_recovered" })

        val second = StreakRecoveryCommitter.tryCommit(
            store, zone = zone, recoveryId = "rec-2", protection = protection(),
        )
        assertTrue(second is StreakRecoveryCommitter.Result.Rejected)
        assertEquals(
            1,
            store.snapshots.value.events.count { it.type == "streak_recovered" },
        )
    }

    @Test fun insufficientDurationDoesNotConsume() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        seedCompleted(store, "b", today, 20, grant = fingerprint)

        val result = StreakRecoveryCommitter.tryCommit(store, zone = zone, protection = protection())
        assertTrue(result is StreakRecoveryCommitter.Result.Rejected)
        assertFalse(store.snapshots.value.events.any { it.type == "streak_recovered" })
        assertTrue(StreakRecoveryPolicy.tokenAvailable(store.snapshots.value.events, store.millis()))
    }

    @Test fun substitutedAppsDoNotQualify() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        val calendarFp = StreakRecoveryProtection.fingerprint(listOf("com.google.android.calendar"), false)
        seedCompleted(store, "b", today, 40, grant = calendarFp)

        val result = StreakRecoveryCommitter.tryCommit(store, zone = zone, protection = protection())
        assertTrue(result is StreakRecoveryCommitter.Result.Rejected)
        assertEquals(
            "insufficient_duration",
            (result as StreakRecoveryCommitter.Result.Rejected).reason,
        )
        assertFalse(store.snapshots.value.events.any { it.type == "streak_recovered" })
    }

    @Test fun missingProtectionRejected() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        seedCompleted(store, "b", today, 40, grant = fingerprint)
        val result = StreakRecoveryCommitter.tryCommit(store, zone = zone, protection = null)
        assertTrue(result is StreakRecoveryCommitter.Result.Rejected)
        assertEquals("protection_required", (result as StreakRecoveryCommitter.Result.Rejected).reason)
    }

    @Test fun inactiveProtectionRejectedEvenWhenDurationMet() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        seedCompleted(store, "b", today, 40, grant = fingerprint)
        val result = StreakRecoveryCommitter.tryCommit(
            store,
            zone = zone,
            protection = protection(),
            protectionActive = false,
        )
        assertTrue(result is StreakRecoveryCommitter.Result.Rejected)
        assertEquals("protection_inactive", (result as StreakRecoveryCommitter.Result.Rejected).reason)
        assertFalse(store.snapshots.value.events.any { it.type == "streak_recovered" })
        assertTrue(StreakRecoveryPolicy.tokenAvailable(store.snapshots.value.events, store.millis()))
    }

    @Test fun forgedRecoveryWithoutPolicyMetadataRejected() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        val missed = today.minusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
        val ok = store.append(
            HistoryEvent(
                id = "forged",
                type = "streak_recovered",
                session = "forged",
                at = now,
                tz = zone.id,
                breakEnd = missed,
            ),
        )
        assertFalse(ok)
        assertFalse(store.snapshots.value.events.any { it.type == "streak_recovered" })
    }

    @Test fun fullyFormedRecoveryStillRequiresCommitterAuthorization() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        val forged = StreakRecoveryPolicy.buildRecoveryEvent(
            challenge = StreakRecoveryPolicy.Challenge(
                missedDay = today.minusDays(1), recoveryDay = today,
                baselineMinutes = 30, requiredMinutes = 40, requiredFocusedMs = 40 * 60_000L,
            ),
            sessions = emptyList(),
            now = now,
            zone = zone,
            recoveryId = "forged-wellformed",
        )
        assertFalse("naked append must not mint a recovery bridge", store.append(forged))
        assertFalse(store.snapshots.value.events.any { it.type == StreakRecoveryPolicy.WIRE_TYPE })
    }

    @Test fun ignoresCallerSessionsNotInStore() = runBlocking {
        val now = at(today, 18)
        val clock = MutableClock(now - 40L * 24 * 60 * 60 * 1000, zone)
        val store = openStore(clock)
        store.load()
        clock.nowMs = now
        seedCompleted(store, "a", today.minusDays(2), 30)
        val result = StreakRecoveryCommitter.tryCommit(store, zone = zone, protection = protection())
        assertTrue(result is StreakRecoveryCommitter.Result.Rejected)
        assertFalse(store.snapshots.value.events.any { it.type == "streak_recovered" })
    }

    private fun at(day: LocalDate, hour: Int, z: ZoneId): Long =
        day.atTime(hour, 0).atZone(z).toInstant().toEpochMilli()

    private fun bound(day: LocalDate, z: ZoneId, frozenAt: Long) = StreakRecoveryProtection.BoundProfile(
        fingerprint = fingerprint,
        packageNames = packages,
        allowListMode = false,
        recoveryDay = day,
        missedDay = day.minusDays(1),
        frozenAt = frozenAt,
    )

    private suspend fun seedCompletedOn(
        store: FocusHistoryStore,
        id: String,
        day: LocalDate,
        minutes: Int,
        grant: String?,
        z: ZoneId,
    ) {
        val start = at(day, 9, z)
        val end = start + minutes * 60_000L
        assertTrue(store.append(
            HistoryEvent(
                id = "start-$id", type = "started", session = id, at = start, tz = z.id,
                plannedEnd = end, tier = "easy", source = "manual", name = "Focus", grant = grant,
            ),
        ))
        assertTrue(store.append(
            HistoryEvent(id = "end-$id", type = "completed", session = id, at = end, tz = z.id),
        ))
    }

    private fun wellFormedRecovery(id: String, at: Long, missed: LocalDate, z: ZoneId) = HistoryEvent(
        id = id,
        type = StreakRecoveryPolicy.WIRE_TYPE,
        session = id,
        at = at,
        tz = z.id,
        breakEnd = missed.atStartOfDay(z).toInstant().toEpochMilli(),
        reason = StreakRecoveryPolicy.REASON,
        originRoute = StreakRecoveryPolicy.ORIGIN,
        grant = id,
        name = "Streak recovery",
    )

    /** Commit must re-evaluate cooldown inside the store lock, using the store clock, not caller `now`. */
    @Test fun commitReevaluatesCooldownUnderStoreLock() = runBlocking {
        val z = ZoneOffset.UTC
        val boundary = at(today, 18, z)
        val last = boundary - StreakRecoveryPolicy.COOLDOWN_MS
        val dir = createTempDirectory("flint-locked-cooldown").toFile()
        val clock = MutableClock(last - 40L * 24 * 60 * 60 * 1000, z)
        val store = FocusHistoryStore(directory = dir, clock = clock, zone = { z })
        store.load() // durable historyStart early enough to admit all later evidence
        File(dir, "events.v1.jsonl").appendText(
            HistoryCodec.encode(wellFormedRecovery("seeded", last, today.minusDays(10), z)) + "\n",
        )
        clock.nowMs = boundary - 1
        store.load()
        seedCompletedOn(store, "streak", today.minusDays(2), 30, null, z)
        seedCompletedOn(store, "recovery", today, 40, fingerprint, z)

        // Caller claims a time well past the boundary; the authoritative store clock is 1ms short.
        val result = StreakRecoveryCommitter.tryCommit(
            store,
            now = boundary + 2L * 24 * 60 * 60 * 1000,
            zone = z,
            recoveryId = "must-not-commit",
            protection = bound(today, z, clock.nowMs),
        )
        assertEquals(
            "token_cooldown",
            (result as? StreakRecoveryCommitter.Result.Rejected)?.reason,
        )
        assertEquals(1, store.snapshots.value.events.count {
            it.type == StreakRecoveryPolicy.WIRE_TYPE || it.knownType == HistoryEventType.STREAK_RECOVERED
        })
    }

    /** Exact store-clock boundary succeeds even when the caller's `now` is still stale. */
    @Test fun commitAtExactCooldownBoundaryUsesStoreClock() = runBlocking {
        val z = ZoneOffset.UTC
        val boundary = at(today, 18, z)
        val last = boundary - StreakRecoveryPolicy.COOLDOWN_MS
        val dir = createTempDirectory("flint-boundary-commit").toFile()
        val clock = MutableClock(last - 40L * 24 * 60 * 60 * 1000, z)
        val store = FocusHistoryStore(directory = dir, clock = clock, zone = { z })
        store.load()
        File(dir, "events.v1.jsonl").appendText(
            HistoryCodec.encode(wellFormedRecovery("seeded", last, today.minusDays(10), z)) + "\n",
        )
        clock.nowMs = boundary
        store.load()
        seedCompletedOn(store, "streak", today.minusDays(2), 30, null, z)
        seedCompletedOn(store, "recovery", today, 40, fingerprint, z)

        val result = StreakRecoveryCommitter.tryCommit(
            store,
            now = boundary - 2L * 24 * 60 * 60 * 1000,
            zone = z,
            recoveryId = "boundary-commit",
            protection = bound(today, z, clock.nowMs),
        )
        assertTrue("expected success, got $result", result is StreakRecoveryCommitter.Result.Success)
        assertEquals(boundary, (result as StreakRecoveryCommitter.Result.Success).event.at)
    }

    /** Cooldown is reconstructed from durable events after reopen; rollback never shortens it. */
    @Test fun successSurvivesReopenAndClockRollbackDoesNotShortenCooldown() = runBlocking {
        val z = ZoneOffset.UTC
        val boundary = at(today, 18, z)
        val clock = MutableClock(boundary - 40L * 24 * 60 * 60 * 1000, z)
        val dir = createTempDirectory("flint-cooldown-persist").toFile()
        val store = FocusHistoryStore(directory = dir, clock = clock, zone = { z })
        store.load()
        clock.nowMs = boundary
        seedCompleted(store, "a", today.minusDays(2), 30)
        seedCompleted(store, "b", today, 40, grant = fingerprint)
        assertTrue(StreakRecoveryCommitter.tryCommit(
            store, zone = z, recoveryId = "persist-cooldown", protection = bound(today, z, boundary),
        ) is StreakRecoveryCommitter.Result.Success)

        val rolledBack = FocusHistoryStore(
            directory = dir, clock = MutableClock(boundary - 1, z), zone = { z },
        ).also { it.load() }
        val events = rolledBack.snapshots.value.events
        assertEquals(1, events.count { it.knownType == HistoryEventType.STREAK_RECOVERED })
        assertEquals(boundary, StreakRecoveryPolicy.lastSuccessfulRecoveryAt(events))
        assertEquals(boundary + StreakRecoveryPolicy.COOLDOWN_MS, StreakRecoveryPolicy.nextTokenAvailableAt(events))
        assertFalse(StreakRecoveryPolicy.tokenAvailable(events, boundary - 1))

        val reopenedAtBoundary = FocusHistoryStore(
            directory = dir,
            clock = MutableClock(boundary + StreakRecoveryPolicy.COOLDOWN_MS, z),
            zone = { z },
        ).also { it.load() }
        assertTrue(StreakRecoveryPolicy.tokenAvailable(reopenedAtBoundary.snapshots.value.events, reopenedAtBoundary.millis()))
    }
}
