import Foundation

/// Explicitly saved immutable report, never refreshed with new HealthKit data.
public struct PulseAssessmentSnapshot: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let measuredAt: Date
    public let savedAt: Date
    public let precision: Bool
    public let outcome: String
    public let rounds: [PulseMeasurementSession.Optical]
    public let reason: String?
    public let rate: Double?
    /// Optional for v1 compatibility; indices match rounds, nil means not saved.
    public let traces: [PulseArchive.Trace?]?
    public let constitution: ConstitutionStandardScore.Record?
    public let text: String
    public init?(assessment: PulseAssessment, savedAt: Date, text: String, traces: [PulseArchive.Trace?]? = nil, constitution: ConstitutionStandardScore.Record? = nil) {
        guard savedAt.timeIntervalSince1970.isFinite, savedAt >= assessment.date,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 100000 else { return nil }
        if let traces {
            guard traces.count == assessment.rounds.count else { return nil }
            for (round, trace) in zip(assessment.rounds, traces) {
                if let trace {
                    guard PulseArchive.Trace(channel: trace.channel, points: trace.points) != nil,
                          trace.channel == round.channel,
                          let end = trace.points.last?.seconds,
                          abs(end - round.end.timeIntervalSince(round.start)) <= 0.01 else { return nil }
                }
            }
        }
        if let constitution {
            guard ConstitutionStandardScore.verified(constitution, through: savedAt) != nil else { return nil }
        }
        self.constitution = constitution
        self.traces = traces
        id = assessment.id; measuredAt = assessment.date; self.savedAt = savedAt
        precision = assessment.precision; outcome = assessment.outcome.rawValue
        rounds = assessment.rounds; reason = assessment.reason; rate = assessment.rate; self.text = text
    }
    public var isValid: Bool {
        guard let outcome = PulseAssessment.Outcome(rawValue: outcome),
              let assessment = PulseAssessment(id: id, precision: precision, outcome: outcome, rounds: rounds, date: measuredAt, reason: reason),
              let rebuilt = Self(assessment: assessment, savedAt: savedAt, text: text, traces: traces, constitution: constitution) else { return false }
        return self == rebuilt
    }
    public var outcomeLabel: String {
        switch outcome {
        case "accepted": return "实验初筛通过"
        case "inconsistent": return "三轮差异过大"
        case "rejected": return "未通过质量初筛"
        case "stopped": return "已停止"
        default: return "未知"
        }
    }
}
public struct PulseAssessmentSnapshotArchive: Codable, Equatable, Sendable {
    public let version: Int
    public private(set) var records: [PulseAssessmentSnapshot]
    public init() { version = 1; records = [] }
    public var isValid: Bool {
        version == 1 && Set(records.map(\.id)).count == records.count && records.allSatisfy(\.isValid)
    }
    @discardableResult public mutating func save(_ value: PulseAssessmentSnapshot) -> Bool {
        guard isValid, value.isValid else { return false }
        if let prior = records.first(where: { $0.id == value.id }) { return prior == value }
        records.append(value); return true
    }
    public mutating func remove(_ id: UUID) { records.removeAll { $0.id == id } }
}
