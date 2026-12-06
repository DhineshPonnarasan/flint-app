import CryptoKit
import FamilyControls
import Foundation

/// Architecture (protected streak recovery) — mirrors Android `StreakRecoveryProtection`.
///
/// Freeze the established Screen Time selection at offer bind time; reuse the existing
/// timed session shield for the challenge duration (no second arbitrary penalty); credit
/// only sessions whose opaque selection fingerprint matches the freeze. Do not infer
/// distraction from category or usage surveillance.
///
/// Rolling 30-day token: `StreakRecoveryPolicy.cooldownMs` wall-clock milliseconds after
/// the last well-formed `streak_recovered.at` (timezone-independent; DST does not stretch it).
public enum StreakRecoveryProtection {
    public static let fingerprintVersion = "v1"

    public struct BoundProfile: Equatable, Sendable, Codable {
        public var fingerprint: String
        public var applicationCount: Int
        public var allowListMode: Bool
        public var recoveryDay: Date
        public var missedDay: Date
        public var frozenAtMs: Int64
        public var qualifiedSessionIds: [String]
        /// Latched when Screen Time authorization or shield enforcement fails mid-challenge.
        public var enforcementBroken: Bool
        /// Process/watch generation that stamped this freeze. Only the process that bound the
        /// freeze can vouch for uninterrupted enforcement; a freeze restored by another process
        /// generation fails closed. Nil is a legacy freeze written before this field existed.
        public var watchGeneration: String?

        public var isEmpty: Bool { applicationCount <= 0 || fingerprint.isEmpty }

        public init(
            fingerprint: String,
            applicationCount: Int,
            allowListMode: Bool,
            recoveryDay: Date,
            missedDay: Date,
            frozenAtMs: Int64,
            qualifiedSessionIds: [String] = [],
            enforcementBroken: Bool = false,
            watchGeneration: String? = nil
        ) {
            self.fingerprint = fingerprint
            self.applicationCount = applicationCount
            self.allowListMode = allowListMode
            self.recoveryDay = recoveryDay
            self.missedDay = missedDay
            self.frozenAtMs = frozenAtMs
            self.qualifiedSessionIds = qualifiedSessionIds
            self.enforcementBroken = enforcementBroken
            self.watchGeneration = watchGeneration
        }

        enum CodingKeys: String, CodingKey {
            case fingerprint, applicationCount, allowListMode, recoveryDay, missedDay
            case frozenAtMs, qualifiedSessionIds, enforcementBroken, watchGeneration
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            fingerprint = try c.decode(String.self, forKey: .fingerprint)
            applicationCount = try c.decode(Int.self, forKey: .applicationCount)
            allowListMode = try c.decode(Bool.self, forKey: .allowListMode)
            recoveryDay = try c.decode(Date.self, forKey: .recoveryDay)
            missedDay = try c.decode(Date.self, forKey: .missedDay)
            frozenAtMs = try c.decode(Int64.self, forKey: .frozenAtMs)
            qualifiedSessionIds = try c.decodeIfPresent([String].self, forKey: .qualifiedSessionIds) ?? []
            enforcementBroken = try c.decodeIfPresent(Bool.self, forKey: .enforcementBroken) ?? false
            watchGeneration = try c.decodeIfPresent(String.self, forKey: .watchGeneration)
        }
    }

    /// Pure start gate for Start Focus during an active freeze (no FamilyControls tokens required).
    public enum SelectionGate: Equatable, Sendable {
        case allow
        case refuse(reason: String)

        public static let mismatchedSelection = "selection_mismatch"
        public static let missingFreeze = "missing_freeze"
        public static let enforcementBroken = "protection_inactive"
        public static let authorizationRevoked = "authorization_revoked"

        public static func evaluate(
            freeze: BoundProfile?,
            selectionFingerprint: String,
            authorizationApproved: Bool,
            requireFreeze: Bool
        ) -> SelectionGate {
            guard requireFreeze else { return .allow }
            guard let freeze else { return .refuse(reason: missingFreeze) }
            guard !freeze.isEmpty else { return .refuse(reason: "empty_protection") }
            if freeze.enforcementBroken { return .refuse(reason: enforcementBroken) }
            if !authorizationApproved { return .refuse(reason: authorizationRevoked) }
            if selectionFingerprint.isEmpty || selectionFingerprint != freeze.fingerprint {
                return .refuse(reason: mismatchedSelection)
            }
            return .allow
        }
    }

    /// Opaque digest matching `FlintSessionShielding.fingerprint(of:)` — no raw tokens stored.
    public static func fingerprint(of selection: FamilyActivitySelection) -> String {
        let encoder = JSONEncoder()
        func encoded<T: Encodable>(_ tokens: Set<T>, _ tag: String) -> [String] {
            tokens.map { tag + ((try? encoder.encode($0))?.base64EncodedString() ?? "?") }
        }
        let parts = (encoded(selection.applicationTokens, "a:") + encoded(selection.categoryTokens, "c:")
                     + encoded(selection.webDomainTokens, "w:")
                     + ["entireCategory:\(selection.includeEntireCategory)"]).sorted()
        let digest = SHA256.hash(data: Data(parts.joined(separator: "\n").utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func applicationCount(of selection: FamilyActivitySelection) -> Int {
        selection.applicationTokens.count + selection.categoryTokens.count + selection.webDomainTokens.count
    }

    public static func qualifyingSessionIds(
        events: [FlintHistoryEvent],
        fingerprint: String,
        extra: Set<String> = []
    ) -> Set<String> {
        guard !fingerprint.isEmpty else { return extra }
        var ids = extra
        for event in events where event.type == .started && event.grant == fingerprint {
            ids.insert(event.session)
        }
        return ids
    }

    public static func focusedMs(
        on day: Date,
        sessions: [FlintHistorySessionSummary],
        calendar: Calendar,
        events: [FlintHistoryEvent],
        fingerprint: String,
        extraQualifiedIds: Set<String> = []
    ) -> Int64 {
        let qualified = qualifyingSessionIds(
            events: events, fingerprint: fingerprint, extra: extraQualifiedIds)
        guard !qualified.isEmpty else { return 0 }
        return sessions.filter {
            $0.outcome == .completed &&
                qualified.contains($0.id) &&
                calendar.isDate($0.endedAt, inSameDayAs: day)
        }.reduce(0) { partial, session in
            partial + Int64(max(0, session.focusedSeconds) * 1000)
        }
    }
}

/// Durable freeze of the established selection fingerprint for one recovery day.
public final class RecoveryChallengeGuardStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "flint.streakRecovery.challenge.v1"
    private let lock = NSLock()
    /// One token per *process*, shared by every guard instance in that process. iOS constructs
    /// a fresh guard at several call sites, so a per-instance token would wrongly fail a live,
    /// uninterrupted challenge; a process token differs only across termination/relaunch. Tests
    /// inject a token to model a restart deterministically.
    private let processGeneration: String

    public init(
        defaults: UserDefaults = UserDefaults.flintGroup ?? .standard,
        processGeneration: String? = nil
    ) {
        self.defaults = defaults
        self.processGeneration = processGeneration ?? Self.currentProcessGeneration
    }

    /// Shared with the commit gate in `FlintHistoryStore` so a restored freeze cannot be
    /// committed even if a caller supplies a stale `protectionActive=true`. Public so tests can
    /// stamp a legitimate same-process profile; it is a per-process random value, not a secret.
    public static let currentProcessGeneration = UUID().uuidString

    public func current() -> StreakRecoveryProtection.BoundProfile? {
        lock.lock(); defer { lock.unlock() }
        return readUnlocked()
    }

    /// True only when a freeze exists, is not durably broken, AND was stamped by this process's
    /// generation. Current Screen Time authorization is deliberately not consulted here: it
    /// cannot prove enforcement was continuous while Flint was terminated. A freeze bound by a
    /// previous process (or with no stamp) fails closed on every gate/commit read.
    public func isEnforcementIntact() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let profile = readUnlocked() else { return false }
        return !profile.enforcementBroken && profile.watchGeneration == processGeneration
    }

    /// Latch broken once per freeze; survives process death via the encoded profile.
    public func markEnforcementBroken() {
        lock.lock(); defer { lock.unlock() }
        guard var profile = readUnlocked(), !profile.enforcementBroken else { return }
        profile.enforcementBroken = true
        writeUnlocked(profile)
    }

    @discardableResult
    public func ensureFrozen(
        fingerprint: String,
        applicationCount: Int,
        allowListMode: Bool,
        recoveryDay: Date,
        missedDay: Date,
        frozenAtMs: Int64
    ) -> StreakRecoveryProtection.BoundProfile? {
        lock.lock(); defer { lock.unlock() }
        if let existing = readUnlocked(), Calendar.current.isDate(existing.recoveryDay, inSameDayAs: recoveryDay) {
            return existing
        }
        guard applicationCount > 0, !fingerprint.isEmpty else { return nil }
        let bound = StreakRecoveryProtection.BoundProfile(
            fingerprint: fingerprint,
            applicationCount: applicationCount,
            allowListMode: allowListMode,
            recoveryDay: recoveryDay,
            missedDay: missedDay,
            frozenAtMs: frozenAtMs,
            enforcementBroken: false,
            watchGeneration: processGeneration
        )
        writeUnlocked(bound)
        return bound
    }

    public func qualify(sessionID: String, fingerprint: String) {
        lock.lock(); defer { lock.unlock() }
        guard var profile = readUnlocked() else { return }
        guard !profile.enforcementBroken else { return }
        guard profile.fingerprint == fingerprint else { return }
        if !profile.qualifiedSessionIds.contains(sessionID) {
            profile.qualifiedSessionIds.append(sessionID)
            writeUnlocked(profile)
        }
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: key)
    }

    public func clearIfDay(_ day: Date, calendar: Calendar = .current) {
        guard let existing = current(), calendar.isDate(existing.recoveryDay, inSameDayAs: day) else { return }
        clear()
    }

    private func readUnlocked() -> StreakRecoveryProtection.BoundProfile? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(StreakRecoveryProtection.BoundProfile.self, from: data)
    }

    private func writeUnlocked(_ profile: StreakRecoveryProtection.BoundProfile) {
        if let data = try? JSONEncoder().encode(profile) {
            defaults.set(data, forKey: key)
        }
    }
}
