import Foundation

/// Descriptive comparisons only. Never fills a failed attempt or claims a
/// clinical trend. Device/exposure/posture are not stored in legacy archives.
public enum PulseHistoryComparison {
    private struct Window: Hashable {
        let start: Date
        let end: Date
        let channel: String
        let hand: String?
        init(_ optical: PulseMeasurementSession.Optical) {
            start = optical.start; end = optical.end; channel = optical.channel; hand = optical.hand?.rawValue
        }
    }
    public struct Comparison: Equatable, Sendable {
        public let priorIDs: [UUID]
        public let days: Int
        public let medianRate: Double
        public let difference: Double
        public let first: Date
        public let last: Date
    }
    public static func compare(_ assessment: PulseAssessment, entries: [PulseArchive.Entry], calendar: Calendar = .current) -> Comparison? {
        guard assessment.outcome == .accepted, let rate = assessment.rate,
              let current = assessment.rounds.first, let hand = current.hand,
              assessment.rounds.allSatisfy({ $0.hand == hand && $0.channel == current.channel }),
              ["red", "green", "blue"].contains(current.channel) else { return nil }
        let cutoff = current.start.addingTimeInterval(-30 * 86400)
        let counts = Dictionary(grouping: entries, by: \.id)
        let windows = Dictionary(grouping: entries, by: { Window($0.optical) })
        // Identical optical windows with distinct IDs are equally ambiguous.
        let candidates = entries.filter { entry in
            let o = entry.optical
            return counts[entry.id]?.count == 1 && o.hasValidMetadata && o.hand == hand && o.channel == current.channel &&
                o.start >= cutoff && o.end < current.start &&
                abs(o.end.timeIntervalSince(o.start) - current.end.timeIntervalSince(current.start)) <= 2 &&
                windows[Window(o)]?.count == 1
        }
        // Overlapping sessions cannot count as independent prior observations.
        let sorted = candidates.sorted { $0.optical.start < $1.optical.start }
        var independent: [PulseArchive.Entry] = []
        var latestPriorEnd = Date.distantPast
        for (index, entry) in sorted.enumerated() {
            let overlapPrior = latestPriorEnd > entry.optical.start
            let overlapNext = index + 1 < sorted.count && sorted[index + 1].optical.start < entry.optical.end
            if !overlapPrior && !overlapNext { independent.append(entry) }
            latestPriorEnd = max(latestPriorEnd, entry.optical.end)
        }
        let days = Dictionary(grouping: independent, by: { calendar.startOfDay(for: $0.optical.end) })
        var daily: [Double] = []
        for group in days.values {
            if let value = Self.median(group.map { $0.optical.rate }) { daily.append(value) }
        }
        guard days.count >= 3, let priorMedian = Self.median(daily),
              let first = independent.map(\.optical.start).min(), let last = independent.map(\.optical.end).max() else { return nil }
        return Comparison(priorIDs: independent.sorted { $0.optical.start < $1.optical.start }.map(\.id),
                          days: days.count, medianRate: priorMedian, difference: rate - priorMedian, first: first, last: last)
    }
    private static func median(_ values: [Double]) -> Double? {
        let sorted = values.sorted(); guard !sorted.isEmpty else { return nil }
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }
    public static func snapshotRateDifference(current: PulseAssessmentSnapshot, previous: PulseAssessmentSnapshot) -> Double? {
        guard current.isValid, previous.isValid, current.id != previous.id,
              current.measuredAt > previous.measuredAt, current.precision == previous.precision,
              let rate = current.rate, let oldRate = previous.rate,
              let now = current.rounds.first, let old = previous.rounds.first, let hand = now.hand,
              ["red", "green", "blue"].contains(now.channel),
              current.rounds.allSatisfy({ $0.hand == hand && $0.channel == now.channel }),
              previous.rounds.allSatisfy({ $0.hand == hand && $0.channel == now.channel && $0.end < now.start }),
              abs(now.end.timeIntervalSince(now.start) - old.end.timeIntervalSince(old.start)) <= 2 else { return nil }
        return rate - oldRate
    }
    public struct ConstitutionDelta: Identifiable, Equatable, Sendable {
        public let table: ConstitutionStandardScore.Table
        public let before: Double
        public let after: Double
        public let previousOutcome: ConstitutionStandardScore.Outcome
        public let currentOutcome: ConstitutionStandardScore.Outcome
        public var id: Int { table.rawValue }
    }
    public static func constitutionChanges(current: ConstitutionStandardScore.Record, previous: ConstitutionStandardScore.Record) -> [ConstitutionDelta] {
        guard previous.id != current.id, previous.date < current.date,
              ConstitutionStandardScore.verified(current, through: current.date) != nil,
              ConstitutionStandardScore.verified(previous, through: current.date) != nil else { return [] }
        return current.results.compactMap { after in
            guard let before = previous.results.first(where: { $0.table == after.table }) else { return nil }
            return ConstitutionDelta(table: after.table, before: before.score, after: after.score,
                                     previousOutcome: before.outcome, currentOutcome: after.outcome)
        }
    }
}
