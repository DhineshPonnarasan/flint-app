package com.flint.peakfocus.core.history

import java.time.Clock
import java.time.Instant
import java.time.ZoneId
import kotlin.io.path.createTempDirectory
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SeededRuntimeParityTest {
    @Test fun seededJsonlMaterializesCompletedSessions() = runBlocking {
        val zone = ZoneId.of("America/New_York")
        val now = 1795168871763L
        val dir = createTempDirectory("seed-parity").toFile()
        val log = java.io.File(dir, "events.v1.jsonl")
        log.writeText(
            """
            {"v":1,"id":"start-d2","type":"started","session":"d2","at":1795010400000,"tz":"America/New_York","plannedEnd":1795012200000,"tier":"easy","source":"manual","name":"Deep study"}
            {"v":1,"id":"end-d2","type":"completed","session":"d2","at":1795012200000,"tz":"America/New_York","timeConfidence":{"kind":"certain"}}
            {"v":1,"id":"start-today","type":"started","session":"today1","at":1795165200000,"tz":"America/New_York","plannedEnd":1795167600000,"tier":"easy","source":"manual","name":"Focus"}
            {"v":1,"id":"end-today","type":"completed","session":"today1","at":1795167600000,"tz":"America/New_York","timeConfidence":{"kind":"certain"}}
            """.trimIndent().trim() + "\n"
        )
        java.io.File(dir, "metadata.v1.json").writeText(
            """{"v":1,"createdAt":1791648000000,"clearedAt":null,"compactedDay":null,"degraded":false,"pendingClear":null,"keepSessions":[]}"""
        )
        val store = FocusHistoryStore(dir, Clock.fixed(Instant.ofEpochMilli(now), zone), zone = { zone })
        val snap = store.load()
        val sessions = FocusHistoryAggregator.sessions(snap.events, now, emptySet())
        val completed = sessions.filter { it.outcome == SessionOutcome.COMPLETED }
        assertEquals("events=${snap.events.size} sessions=${sessions.map { it.id to it.outcome }}", 2, completed.size)
        val summary = FocusHistoryAggregator.summarize(snap, now, zone, emptySet())
        assertTrue("streak=${summary.streak} best=${summary.bestRecordedStreak} avail=${summary.availability}", summary.streak >= 1)
    }
}
