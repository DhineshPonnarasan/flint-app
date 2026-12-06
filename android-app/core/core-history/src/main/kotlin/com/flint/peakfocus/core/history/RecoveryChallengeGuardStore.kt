package com.flint.peakfocus.core.history

import java.io.File
import java.time.LocalDate
import java.util.UUID
import java.util.concurrent.atomic.AtomicReference

/**
 * Durable freeze of the established protection profile for one recovery day.
 * First successful bind wins; later mutations to the live blocklist cannot replace it.
 *
 * [markEnforcementBroken] latches when OS protection drops mid-challenge (e.g. Accessibility
 * revoke). A broken freeze still locks the UI selection, but [isEnforcementIntact] is false so
 * commit cannot award recovery after unprotected time.
 */
class RecoveryChallengeGuardStore(directory: File) {
    private val file = File(directory, "recovery-challenge.v1.json")
    private val cached = AtomicReference<StreakRecoveryProtection.BoundProfile?>(null)
    @Volatile private var enforcementBroken = false
    /**
     * Identity of the process/watch generation that can vouch for continuity of the active
     * freeze. A fresh process gets a new [watchGeneration]; a freeze bound by a previous
     * generation cannot prove uninterrupted enforcement across that process death, so
     * [noteWatchStarted] fails closed instead of treating a fresh healthy sample as proof.
     */
    private val watchGeneration: String = UUID.randomUUID().toString()
    @Volatile private var storedWatchGeneration: String? = null

    fun current(): StreakRecoveryProtection.BoundProfile? {
        cached.get()?.let { return it }
        val loaded = read()
        cached.set(loaded)
        return loaded
    }

    /**
     * True only when a freeze exists, is not durably broken, AND its continuity was stamped by
     * this process/watch generation. The generation check lives here, on the gate every commit
     * and eligibility read passes through, so it holds even if [noteWatchStarted] never ran
     * (transient startup read failure, or a caller that bypasses the app-shell hook).
     */
    fun isEnforcementIntact(): Boolean {
        val profile = current() ?: return false
        if (enforcementBroken) return false
        // current() above has loaded storedWatchGeneration from the sidecar. A freeze bound by
        // another generation (or one with no stamp) cannot prove uninterrupted enforcement.
        return storedWatchGeneration == watchGeneration
    }

    /**
     * Called once by the app-shell watcher at process start, before it samples health.
     *
     * A freeze bound by a *previous* process generation cannot prove that enforcement stayed
     * intact while Flint was dead (Path A may have dropped and reconnected unseen). Fail closed
     * by latching [enforcementBroken] durably instead of letting a fresh healthy sample arm a
     * new watcher and treat the restart itself as proof of continuity. Idempotent: a freeze
     * bound by this same generation, or one already latched, is left alone.
     */
    @Synchronized
    fun noteWatchStarted() {
        val existing = current() ?: return // no freeze yet — nothing whose continuity is in doubt
        if (enforcementBroken) return
        // current() above has already loaded storedWatchGeneration from the sidecar.
        val owner = storedWatchGeneration
        // A freeze with no stamped generation predates durable continuity tracking. Its
        // continuity across this process start is equally unverifiable, so fail closed.
        if (owner == null || owner != watchGeneration) {
            enforcementBroken = true
            write(existing, broken = true)
        }
    }

    /** Latch broken once per freeze; survives process death via the JSON sidecar field. */
    @Synchronized
    fun markEnforcementBroken() {
        val existing = current() ?: return
        if (enforcementBroken) return
        enforcementBroken = true
        write(existing, broken = true)
    }

    /**
     * Bind once for [recoveryDay]. Returns the frozen profile (existing or newly written).
     * Empty package lists are rejected and leave any prior same-day freeze untouched.
     */
    @Synchronized
    fun ensureFrozen(
        packageNames: Collection<String>,
        allowListMode: Boolean,
        recoveryDay: LocalDate,
        missedDay: LocalDate,
        frozenAt: Long,
    ): StreakRecoveryProtection.BoundProfile? {
        val existing = current()
        if (existing != null && existing.recoveryDay == recoveryDay) return existing
        if (existing != null && existing.recoveryDay != recoveryDay) {
            clear()
        }
        val bound = StreakRecoveryProtection.bind(
            packageNames = packageNames,
            allowListMode = allowListMode,
            recoveryDay = recoveryDay,
            missedDay = missedDay,
            frozenAt = frozenAt,
        ) ?: return null
        enforcementBroken = false
        storedWatchGeneration = watchGeneration
        write(bound, broken = false)
        cached.set(bound)
        return bound
    }

    @Synchronized
    fun clear() {
        cached.set(null)
        enforcementBroken = false
        storedWatchGeneration = null
        if (file.exists()) file.delete()
    }

    /** Drop a stale freeze after the recovery day ends or a successful commit. */
    @Synchronized
    fun clearIfDay(day: LocalDate) {
        val existing = current() ?: return
        if (existing.recoveryDay == day) clear()
    }

    private fun read(): StreakRecoveryProtection.BoundProfile? {
        if (!file.isFile) return null
        return try {
            val json = FlatJson.decode(file.readText())
            if ((json["v"] as? Long) != 1L) return null
            @Suppress("UNCHECKED_CAST")
            val packages = (json["packages"] as? List<*>)?.mapNotNull { it as? String }.orEmpty()
            val fingerprint = json["fingerprint"] as? String ?: return null
            val bound = StreakRecoveryProtection.bind(
                packageNames = packages,
                allowListMode = json["allowListMode"] as? Boolean ?: false,
                recoveryDay = LocalDate.parse(json["recoveryDay"] as String),
                missedDay = LocalDate.parse(json["missedDay"] as String),
                frozenAt = json["frozenAt"] as Long,
            )
            enforcementBroken = json["enforcementBroken"] as? Boolean ?: false
            storedWatchGeneration = json["watchGeneration"] as? String
            bound?.takeIf { it.fingerprint == fingerprint }
        } catch (_: Exception) {
            null
        }
    }

    private fun write(profile: StreakRecoveryProtection.BoundProfile, broken: Boolean = enforcementBroken) {
        val payload = FlatJson.encode(
            linkedMapOf(
                "v" to 1L,
                "fingerprint" to profile.fingerprint,
                "allowListMode" to profile.allowListMode,
                "recoveryDay" to profile.recoveryDay.toString(),
                "missedDay" to profile.missedDay.toString(),
                "frozenAt" to profile.frozenAt,
                "packages" to profile.packageNames,
                "enforcementBroken" to broken,
                "watchGeneration" to storedWatchGeneration,
            ),
        )
        val tmp = File(file.parentFile, "${file.name}.tmp")
        tmp.writeText(payload)
        if (!tmp.renameTo(file)) {
            file.writeText(payload)
            tmp.delete()
        }
    }
}
