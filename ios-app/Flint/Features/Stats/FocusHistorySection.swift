import SwiftUI
import FamilyControls
import FlintCore

/// App-owned focus sessions, laid out as M12's comparison card and week strip.
/// Screen Time report content remains in its own extension.
struct FocusHistorySection: View {
    @ObservedObject var history: FocusHistoryModel
    var range: InsightsRange = .week
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Success copy is local UI state: only a durable commit may set it.
    @State private var recoveryDidCommit = false

    private var allDays: [FlintHistoryDay] { history.summary?.days ?? [] }
    private var days: [FlintHistoryDay] {
        range == .week ? allDays : Array(allDays.suffix(1))
    }

    private var hasValues: Bool {
        history.summary.map { $0.availability == .value || $0.availability == .degraded } ?? false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            FlintCard(radius: 24, padding: EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16)) {
                VStack(alignment: .leading, spacing: 18) {
                    comparison
                    if hasValues {
                        Rectangle().fill(FlintBrand.bone(0.08)).frame(height: 1)
                        bars
                        Text("Measured on this phone. Nothing is uploaded.")
                            .font(FlintFont.text(12))
                            .foregroundStyle(FlintBrand.stone)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .multilineTextAlignment(.center)
                    }
                    if let summary = history.summary, summary.availability == .degraded {
                        Text(FocusHistoryText.degraded).flintSecondary(13)
                    }
                    if history.isPreview { Text("DEBUG · Seeded preview events").flintSecondary(12) }
                }
            }
            .accessibilityIdentifier("history.section")

            if StreakPresentationPolicy.showsCard(for: history.summary), let summary = history.summary {
                streakCard(summary)
                if recoveryDidCommit {
                    recoverySuccessCard()
                } else {
                    recoveryCard(summary)
                }
            }

            weekSection
        }
    }

    @ViewBuilder
    private func recoveryCard(_ summary: FlintHistorySummary) -> some View {
        let events = history.snapshotEvents
        let calendar = Calendar.current
        let now = Date()
        let eligibility = StreakRecoveryPolicy.evaluate(
            sessions: summary.sessions,
            events: events,
            now: now,
            calendar: calendar,
            historyStart: history.historyStart,
            readable: summary.availability != .unavailable
        )
        let guardStore = RecoveryChallengeGuardStore()
        let protection: StreakRecoveryProtection.BoundProfile? = {
            guard case .offer(let challenge) = eligibility else { return guardStore.current() }
            guard let selection = FlintGroupStore()?.loadSelection() else { return guardStore.current() }
            return guardStore.ensureFrozen(
                fingerprint: StreakRecoveryProtection.fingerprint(of: selection),
                applicationCount: StreakRecoveryProtection.applicationCount(of: selection),
                allowListMode: false,
                recoveryDay: challenge.recoveryDay,
                missedDay: challenge.missedDay,
                frozenAtMs: Int64(now.timeIntervalSince1970 * 1000)
            ) ?? guardStore.current()
        }()
        // A Screen Time grant alone is not proof that the frozen selection is still enforced.
        let enforcementIntact = guardStore.isEnforcementIntact() &&
            AuthorizationCenter.shared.authorizationStatus == .approved
        let ui = StreakRecoveryPresentation.ui(
            summary: summary,
            events: events,
            now: now,
            calendar: calendar,
            historyStart: history.historyStart,
            protection: protection,
            enforcementIntact: enforcementIntact
        )
        switch ui {
        case .hidden:
            EmptyView()
        case .unavailable(let message):
            FlintCard(radius: 24, padding: EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16)) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(StreakRecoveryPresentation.title)
                        .font(FlintFont.text(17, weight: .semibold))
                        .foregroundStyle(FlintBrand.bone)
                    Text(message)
                        .font(FlintFont.text(14))
                        .foregroundStyle(FlintBrand.stone)
                }
            }
            .accessibilityIdentifier("history.streak.recovery")
        case .offer(let missed, let required, let progress, let expires, let status, let apps, let a11y):
            FlintCard(radius: 24, padding: EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16)) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(StreakRecoveryPresentation.title)
                        .font(FlintFont.text(17, weight: .semibold))
                        .foregroundStyle(FlintBrand.bone)
                    Text(StreakRecoveryPresentation.required(required))
                        .font(FlintFont.text(15))
                        .foregroundStyle(FlintBrand.mist)
                    Text("Missed \(missed)")
                        .font(FlintFont.text(13))
                        .foregroundStyle(FlintBrand.stone)
                    Text(apps)
                        .font(FlintFont.text(13))
                        .foregroundStyle(FlintBrand.stone)
                        .accessibilityIdentifier("history.streak.recovery.apps")
                    Text(StreakRecoveryPresentation.protectionLocked)
                        .font(FlintFont.text(12))
                        .foregroundStyle(FlintBrand.stone)
                    Text(status)
                        .font(FlintFont.text(14, weight: .semibold))
                        .foregroundStyle(FlintBrand.ember)
                    Text(expires)
                        .font(FlintFont.text(12))
                        .foregroundStyle(FlintBrand.stone)
                    Text(StreakRecoveryPresentation.tokenFree)
                        .font(FlintFont.text(12))
                        .foregroundStyle(FlintBrand.stone)
                    Text(StreakRecoveryPresentation.footnote)
                        .font(FlintFont.text(12))
                        .foregroundStyle(FlintBrand.stone)
                    Text("\(progress) minutes logged toward recovery")
                        .font(FlintFont.text(11))
                        .foregroundStyle(FlintBrand.stone)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(a11y)
            .accessibilityIdentifier("history.streak.recovery")
            .task(id: ui.commitTaskID) {
                guard ui.shouldAttemptRecoveryCommit, enforcementIntact else { return }
                let result = StreakRecoveryCommitter.tryCommit(
                    store: FlintHistoryStore.shared,
                    calendar: Calendar.current,
                    activeSessionID: nil,
                    protection: protection,
                    protectionActive: enforcementIntact
                )
                if case .success = result {
                    recoveryDidCommit = true
                    protection.map { guardStore.clearIfDay($0.recoveryDay, calendar: calendar) }
                }
                history.refresh()
            }
        }
    }

    /// Shown only after `StreakRecoveryCommitter` reports a durable success.
    @ViewBuilder
    private func recoverySuccessCard() -> some View {
        FlintCard(radius: 24, padding: EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16)) {
            VStack(alignment: .leading, spacing: 8) {
                Text(StreakRecoveryPresentation.title)
                    .font(FlintFont.text(17, weight: .semibold))
                    .foregroundStyle(FlintBrand.bone)
                Text(StreakRecoveryPresentation.success)
                    .font(FlintFont.text(14))
                    .foregroundStyle(FlintBrand.ember)
                    .accessibilityIdentifier("history.streak.recovery.success")
            }
        }
        .accessibilityIdentifier("history.streak.recovery")
    }

    private func streakCard(_ summary: FlintHistorySummary) -> some View {
        let completedToday = (summary.days.last?.completed ?? 0) > 0
        let mood = StreakEmberMood.forStreak(summary.streak, completedToday: completedToday)
        return FlintCard(radius: 24, padding: EdgeInsets(top: 18, leading: 16, bottom: 16, trailing: 16)) {
            VStack(spacing: 6) {
                FlintStreakEmber(mood: mood, size: StreakFlamePlacement.insights)
                Text("\(summary.streak)")
                    .font(FlintFont.display(56, relativeTo: .largeTitle))
                    .foregroundStyle(FlintBrand.bone)
                Text("DAY STREAK")
                    .font(FlintFont.text(12, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(FlintBrand.stone)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(StreakPresentationPolicy.badgeLabel(for: summary))
        }
        .accessibilityIdentifier("history.streak")
    }

    // MARK: Sentence

    @ViewBuilder private var comparison: some View {
        if let summary = history.summary {
            if summary.availability == .unavailable {
                Text("Focus history unavailable")
                    .font(FlintFont.text(17, weight: .semibold))
                    .foregroundStyle(FlintBrand.mist)
                    .fixedSize(horizontal: false, vertical: true)
            } else if summary.availability == .empty {
                Text("No focus sessions yet. Start one from Today and it will show up here.")
                    .font(FlintFont.text(17, weight: .semibold))
                    .foregroundStyle(FlintBrand.mist)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(sentence)
                    .font(FlintFont.text(17, weight: .semibold))
                    .foregroundStyle(FlintBrand.bone)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(spokenSentence)
            }
        } else {
            Text("Loading focus history…")
                .font(FlintFont.text(17, weight: .semibold))
                .foregroundStyle(FlintBrand.mist)
        }
    }

    private var sentence: AttributedString {
        var text = AttributedString("You focused ")
        var amount = AttributedString(todayText)
        amount.foregroundColor = FlintBrand.emberText
        text += amount
        if let diff = difference {
            text += AttributedString(" today, \(FocusHistoryText.duration(abs(diff))) ")
            text += AttributedString(diff >= 0 ? "more" : "less")
            text += AttributedString(" than your 7-day average.")
        } else {
            text += AttributedString(" today.")
        }
        return text
    }

    private var spokenSentence: String {
        var line = "You focused \(todayText) today"
        if let diff = difference {
            line += ", \(FocusHistoryText.duration(abs(diff))) \(diff >= 0 ? "more" : "less") than your 7-day average"
        }
        return line + "."
    }

    private var todayText: String {
        FocusHistoryText.duration(days.last?.focusedSeconds)
    }

    /// Mean of the days before today that have data; nil when there is nothing to compare.
    private var average: TimeInterval? {
        let prior = allDays.dropLast().compactMap(\.focusedSeconds)
        guard !prior.isEmpty else { return nil }
        return prior.reduce(0, +) / Double(prior.count)
    }

    private var difference: TimeInterval? {
        guard let average, let today = days.last?.focusedSeconds else { return nil }
        return today - average
    }

    // MARK: Bars

    private var bars: some View {
        let today = days.last?.focusedSeconds
        let averageValue = average
        let peak = max(today ?? 0, averageValue ?? 0, 60)
        return HStack(alignment: .bottom, spacing: 16) {
            barColumn(value: today, peak: peak, label: "Focused today", ember: true)
            if let averageValue {
                barColumn(value: averageValue, peak: peak, label: "Your 7-day average", ember: false)
            }
            if range == .today, averageValue == nil {
                Text("Focus a few days to see your average.")
                    .flintSecondary(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity)
    }

    private func barColumn(value: TimeInterval?, peak: TimeInterval, label: String, ember: Bool) -> some View {
        let fraction = max(0.02, min(1, (value ?? 0) / peak))
        return VStack(spacing: 10) {
            VStack {
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(ember
                        ? LinearGradient(stops: [
                            .init(color: FlintBrand.emberTop, location: 0),
                            .init(color: FlintBrand.ember, location: 0.55),
                            .init(color: FlintBrand.ember.opacity(0.25), location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(stops: [
                            .init(color: FlintBrand.bone.opacity(0.22), location: 0),
                            .init(color: FlintBrand.bone.opacity(0.10), location: 0.6),
                            .init(color: FlintBrand.bone.opacity(0.03), location: 1),
                        ], startPoint: .top, endPoint: .bottom))
                    .frame(width: 64, height: max(8, 120 * fraction))
            }
            .frame(height: 140, alignment: .bottom)
            VStack(spacing: 2) {
                Text(FocusHistoryText.duration(value))
                    .font(FlintFont.display(24, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(ember ? FlintBrand.bone : FlintBrand.mist)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label)
                    .font(FlintFont.text(12))
                    .foregroundStyle(FlintBrand.mist)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(FocusHistoryText.duration(value))")
    }

    // MARK: Week

    private var weekSection: some View {
        let week = Array(allDays.suffix(7))
        let peak = max(1, week.compactMap(\.focusedSeconds).max() ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Focus this week").flintSection()
                Spacer()
                Text("focused time").font(FlintFont.text(12)).foregroundStyle(FlintBrand.mist)
            }
            .padding(.horizontal, 4)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(week) { day in
                    let isToday = Calendar.current.isDateInToday(day.start)
                    let height = day.focusedSeconds.map { max(4, 40 * min(1, ($0 / peak))) }
                    if let height {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isToday ? FlintBrand.ember : FlintBrand.bone(0.18))
                            .frame(height: height)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("\(day.start.formatted(date: .abbreviated, time: .omitted)), \(FocusHistoryText.duration(day.focusedSeconds))")
                    } else {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .strokeBorder(FlintBrand.bone(0.2), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                            .frame(height: 4)
                            .frame(maxWidth: .infinity)
                            .accessibilityLabel("\(day.start.formatted(date: .abbreviated, time: .omitted)), no data")
                    }
                }
            }
            .frame(height: 40, alignment: .bottom)
            HStack(spacing: 8) {
                ForEach(week) { day in
                    let isToday = Calendar.current.isDateInToday(day.start)
                    Text(day.start.formatted(.dateTime.weekday(.narrow)))
                        .font(FlintFont.text(11, weight: isToday ? .bold : .regular))
                        .foregroundStyle(isToday ? FlintBrand.bone : FlintBrand.stone)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
