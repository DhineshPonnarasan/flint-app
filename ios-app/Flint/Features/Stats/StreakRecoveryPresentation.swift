import Foundation
import FlintCore

/// App-owned presentation for conditional free streak recovery (policy v1).
enum StreakRecoveryPresentation {
    enum Ui: Equatable {
        case hidden
        case offer(
            missedLabel: String,
            requiredMinutes: Int,
            progressMinutes: Int,
            expiresLabel: String,
            statusLine: String,
            protectedAppsLabel: String,
            accessibilityLabel: String
        )
        case unavailable(message: String)

        /// True only when duration is met *and* the caller proved enforcement intact.
        /// `success` is deliberately not returned here — that copy is reserved for after
        /// the durable commit succeeds.
        var shouldAttemptRecoveryCommit: Bool {
            if case .offer(_, _, _, _, let statusLine, _, _) = self {
                return statusLine == StreakRecoveryPresentation.confirming
            }
            return false
        }

        /// Stable `.task` identity: changes once when the challenge becomes committable.
        var commitTaskID: String { shouldAttemptRecoveryCommit ? "confirming" : "idle" }
    }

    static let title = "Streak recovery"
    static let tokenFree = "1 free recovery every 30 days"
    static let success = "Yesterday is recovered. Your streak continues."
    /// Shown while duration is met but durable commit has not yet succeeded.
    static let confirming = "Challenge met — confirming recovery…"
    static let footnote = "Complete the recovery challenge today to bridge yesterday. No payment or ads."
    static let protectionLocked =
        "These apps stay locked for the recovery challenge. Changing your selection elsewhere will not change this freeze."
    static let protectionDegraded =
        "Protection is off. Re-enable Screen Time authorization — recovery credit pauses until shields can enforce again."
    static let emptyProtection =
        "Choose apps in your Screen Time selection before recovering. Recovery shields that established list — not a new substitute."

    static func required(_ minutes: Int) -> String {
        "Focus \(minutes) minutes today to recover yesterday"
    }

    static func protectedApps(count: Int, allowList: Bool) -> String {
        let mode = allowList ? "Allow-list" : "Block-list"
        return "\(mode) locked: \(count) apps"
    }

    static func ui(
        summary: FlintHistorySummary?,
        events: [FlintHistoryEvent],
        now: Date,
        calendar: Calendar,
        historyStart: Date?,
        protection: StreakRecoveryProtection.BoundProfile? = nil,
        enforcementIntact: Bool = true
    ) -> Ui {
        guard let summary, summary.availability != .unavailable else { return .hidden }
        let eligibility = StreakRecoveryPolicy.evaluate(
            sessions: summary.sessions,
            events: events,
            now: now,
            calendar: calendar,
            historyStart: historyStart,
            readable: summary.availability != .unavailable
        )
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let dateTime = DateFormatter()
        dateTime.calendar = calendar
        dateTime.timeZone = calendar.timeZone
        dateTime.dateStyle = .medium
        dateTime.timeStyle = .short
        switch eligibility {
        case .unavailable(let reason):
            switch reason {
            case "token_cooldown":
                if let next = StreakRecoveryPolicy.nextTokenAvailableAt(events: events) {
                    let label = dateTime.string(from: Date(timeIntervalSince1970: TimeInterval(next) / 1000))
                    return .unavailable(message: "Next free recovery available around \(label)")
                }
                return .unavailable(message:
                    "Your free recovery is cooling down. It returns 30 days after the last success.")
            case "no_prior_streak":
                return .unavailable(message:
                    "Recovery needs an active streak before the missed day.")
            default:
                return .hidden
            }
        case .offer(let challenge):
            guard let protection, !protection.isEmpty,
                  calendar.isDate(protection.recoveryDay, inSameDayAs: challenge.recoveryDay) else {
                return .unavailable(message: emptyProtection)
            }
            // Grant-only progress (Android parity) — sidecar qualifiedSessionIds cannot inflate UI.
            let progressMs = StreakRecoveryProtection.focusedMs(
                on: challenge.recoveryDay,
                sessions: summary.sessions,
                calendar: calendar,
                events: events,
                fingerprint: protection.fingerprint,
                extraQualifiedIds: []
            )
            let progressMin = Int(progressMs / 60_000)
            let durationMet = progressMs >= challenge.requiredFocusedMs
            let status: String
            if !enforcementIntact {
                status = protectionDegraded
            } else if durationMet {
                status = confirming
            } else {
                status = "\(progressMin) of \(challenge.requiredMinutes) minutes completed today"
            }
            let missed = formatter.string(from: challenge.missedDay)
            let today = formatter.string(from: challenge.recoveryDay)
            let apps = protectedApps(count: protection.applicationCount, allowList: protection.allowListMode)
            var label = "\(title). Missed \(missed). \(required(challenge.requiredMinutes)). \(apps). \(tokenFree)"
            if !enforcementIntact { label += ". \(protectionDegraded)" }
            return .offer(
                missedLabel: missed,
                requiredMinutes: challenge.requiredMinutes,
                progressMinutes: min(progressMin, challenge.requiredMinutes),
                expiresLabel: "Expires at the end of \(today)",
                statusLine: status,
                protectedAppsLabel: apps,
                accessibilityLabel: label
            )
        }
    }
}
