import Foundation

/// Last night's sleep shortfall against the personal target, computed
/// independently from the same verified last-night session the Today
/// sleep card shows (Build 32 task ①, GPT review of PR #36, comment
/// 7436680670).
///
/// The seven-day recovery report (`RecoveryLoadReport`) is deliberately
/// NOT used here: its most recent day is the night ending at noon
/// yesterday (the night before last), so pairing it with last night's
/// total duration misreads — the card would show last night's total
/// next to the previous night's shortfall. This function takes last
/// night's session total directly, checks the same night in
/// `SleepHistory` (a record exists, not anomalous) and the manual
/// verification flag, and refuses to compute whenever any of those is
/// missing — never fabricating a number. The report keeps its own
///口径 untouched.
public enum LastNightSleepShortfall {
    public enum RefusalReason: Equatable, Sendable {
        /// No session, or the session has no asleep minutes.
        case noSession
        /// The wake date has no sleep record in history.
        case noRecord
        /// The wake date was not manually verified.
        case notVerified
        /// The wake date's sleep comes from anomalous data.
        case anomalous
    }

    public enum Outcome: Equatable, Sendable {
        case shortfall(minutes: Int, date: Date)
        case reachedTarget(date: Date)
        case refused(RefusalReason)
    }

    /// - Parameters:
    ///   - targetMinutes: personal sleep target in minutes. Nil (or not
    ///     a usable target: non-finite, <= 0, > 1440) means no line is
    ///     shown at all — returns nil.
    ///   - sessionMinutes: last night's session total asleep minutes
    ///     (`SleepSummary.totalAsleepMinutes`, the same value the card
    ///     shows as its main figure). Must be 1...1440: one night cannot
    ///     hold more than 24 hours asleep, so anything above 1440 is
    ///     refused as anomalous rather than trusted.
    ///   - wakeDate: start of the day the night ended on (start of day
    ///     of `sleepWindow.upperBound`).
    ///   - history: daily sleep totals grouped by wake date.
    ///   - verified: whether the wake date was manually verified
    ///     (`RecoveryInputsStore.isSleepVerified(on:)`).
    public static func evaluate(
        targetMinutes: Double?,
        sessionMinutes: Int?,
        wakeDate: Date?,
        history: [SleepHistoryDay],
        verified: Bool,
        calendar: Calendar = .current
    ) -> Outcome? {
        guard let targetMinutes, targetMinutes.isFinite,
              targetMinutes > 0, targetMinutes <= 1440 else { return nil }
        guard let sessionMinutes, sessionMinutes > 0,
              let wakeDate else { return .refused(.noSession) }
        guard sessionMinutes <= 1440 else { return .refused(.anomalous) }
        guard let day = history.first(where: { calendar.isDate($0.date, inSameDayAs: wakeDate) }),
              day.hasRecord else { return .refused(.noRecord) }
        guard day.isAnomalous == false else { return .refused(.anomalous) }
        guard verified else { return .refused(.notVerified) }
        let shortfall = max(0, Int(targetMinutes.rounded()) - sessionMinutes)
        if shortfall > 0 { return .shortfall(minutes: shortfall, date: wakeDate) }
        return .reachedTarget(date: wakeDate)
    }
}
