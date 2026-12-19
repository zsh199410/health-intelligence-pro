import Foundation

/// One immutable observation attempt. Failed/cancelled attempts never
/// borrow a previous rate. Optical acceptance is not medical validation.
public struct PulseAssessment: Identifiable, Equatable, Sendable {
    public enum Outcome: String, Sendable { case accepted, inconsistent, rejected, stopped }
    public let id: UUID
    public let precision: Bool
    public let outcome: Outcome
    public let rounds: [PulseMeasurementSession.Optical]
    public let date: Date
    public let reason: String?
    public init?(id: UUID = UUID(), precision: Bool, outcome: Outcome,
                 rounds: [PulseMeasurementSession.Optical], date: Date, reason: String? = nil) {
        guard date.timeIntervalSince1970.isFinite,
              rounds.allSatisfy({ $0.hasValidMetadata && $0.end <= date }) else { return nil }
        switch outcome {
        case .accepted, .inconsistent:
            if precision {
                var series = PulsePrecisionSeries()
                for round in rounds {
                    guard round.hand != nil, series.append(round) == .accepted else { return nil }
                }
                guard series.isComplete, (series.median != nil) == (outcome == .accepted) else { return nil }
            } else {
                guard outcome == .accepted, rounds.count == 1 else { return nil }
            }
        case .rejected, .stopped:
            guard rounds.isEmpty else { return nil }
        }
        self.id = id; self.precision = precision; self.outcome = outcome
        self.rounds = rounds; self.date = date; self.reason = reason
    }
    public var rate: Double? {
        guard outcome == .accepted else { return nil }
        let rates = rounds.map(\.rate).sorted()
        return rates[rates.count / 2]
    }
    public var spread: Double? {
        guard rounds.count == 3, let low = rounds.map(\.rate).min(), let high = rounds.map(\.rate).max() else { return nil }
        return high - low
    }
    public enum Relation: String, Sendable {
        case overlap = "与光学采集时段有交集"
        case recent = "近期独立记录"
        case older = "较早独立记录"
        case invalid = "时间或数据异常"
    }
    /// Never counts a between-round rest period as a measurement window.
    public func relation(start: Date, end: Date, recentHours: Double,
                         allowOverlap: Bool = true) -> Relation {
        guard start.timeIntervalSince1970.isFinite, end.timeIntervalSince1970.isFinite,
              start <= end, end <= date, recentHours.isFinite, recentHours > 0 else { return .invalid }
        if allowOverlap && rounds.contains(where: { start <= $0.end && end >= $0.start }) { return .overlap }
        return date.timeIntervalSince(end) <= recentHours * 3600 ? .recent : .older
    }
}

/// Descriptive same-source daily medians. Not a medical reference range.
/// The adapter must independently check device identity and manual entries.
public struct PulseAssessmentBaseline: Equatable, Sendable {
    public let days: Int
    public let median: Double
    public let difference: Double
    public init?(current: PulseHealthTrend.Point, prior: [PulseHealthTrend.Point],
                 calendar: Calendar = .current) {
        guard current.value.isFinite, current.value > 0, current.start <= current.end,
              current.end.timeIntervalSince1970.isFinite, !current.source.isEmpty else { return nil }
        let day = calendar.startOfDay(for: current.end)
        guard let cutoff = calendar.date(byAdding: .day, value: -30, to: day) else { return nil }
        let samples = PulseHealthTrend.validated(prior, from: cutoff, through: day)
            .filter { $0.source == current.source && $0.value > 0 && $0.end < day }
        let daily = Dictionary(grouping: samples, by: { calendar.startOfDay(for: $0.end) })
            .values.compactMap { Self.medianValue($0.map(\.value)) }
        guard daily.count >= 7, let median = Self.medianValue(daily) else { return nil }
        days = daily.count; self.median = median; difference = current.value - median
    }
    private static func medianValue(_ values: [Double]) -> Double? {
        let s = values.sorted(); guard !s.isEmpty else { return nil }
        let m = s.count / 2
        return s.count % 2 == 0 ? (s[m-1] + s[m]) / 2 : s[m]
    }
}
