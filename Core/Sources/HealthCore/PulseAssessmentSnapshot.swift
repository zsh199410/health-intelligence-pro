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
    /// Optional for compatibility with snapshots saved before Build 56.
    public let tendencyPrimary: String?
    public let tendencyScore: Double?
    public let text: String
    public init?(assessment: PulseAssessment, savedAt: Date, text: String, traces: [PulseArchive.Trace?]? = nil, constitution: ConstitutionStandardScore.Record? = nil, tendencyPrimary: String? = nil, tendencyScore: Double? = nil) {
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
        if let tendencyScore {
            guard tendencyPrimary != nil, tendencyScore.isFinite, (0...100).contains(tendencyScore) else { return nil }
        }
        self.constitution = constitution
        self.tendencyPrimary = tendencyPrimary
        self.tendencyScore = tendencyScore
        self.traces = traces
        id = assessment.id; measuredAt = assessment.date; self.savedAt = savedAt
        precision = assessment.precision; outcome = assessment.outcome.rawValue
        rounds = assessment.rounds; reason = assessment.reason; rate = assessment.rate; self.text = text
    }
    /// Only current-revision answers may feed a chart or a new interpretation.
    public var verifiedConstitution: ConstitutionStandardScore.Record? {
        guard let constitution else { return nil }
        return ConstitutionStandardScore.verified(constitution, through: savedAt)
    }
    public var hasUnverifiedConstitution: Bool {
        verifiedConstitution == nil && (constitution != nil || text.contains("GB/T 46939"))
    }
    public var constitutionHistoryNotice: String? {
        guard hasUnverifiedConstitution else { return nil }
        return "历史体质资料未按当前题目版本核验；原文仅供回看，不作为当前体质结论、趋势或调养依据。请重新完成问卷。"
    }
    public var exportText: String {
        constitutionHistoryNotice.map { $0 + "\n\n" + text } ?? text
    }
    public var isValid: Bool {
        guard let outcome = PulseAssessment.Outcome(rawValue: outcome),
              let assessment = PulseAssessment(id: id, precision: precision, outcome: outcome, rounds: rounds, date: measuredAt, reason: reason),
              let rebuilt = Self(assessment: assessment, savedAt: savedAt, text: text, traces: traces, tendencyPrimary: tendencyPrimary, tendencyScore: tendencyScore) else { return false }
        // Keep the optical record and original report readable across questionnaire
        // revisions. Old embedded answers are historical, never verified here.
        guard rebuilt.id == id, rebuilt.measuredAt == measuredAt, rebuilt.savedAt == savedAt,
              rebuilt.precision == precision, rebuilt.outcome == self.outcome, rebuilt.rounds == rounds,
              rebuilt.reason == reason, rebuilt.rate == rate, rebuilt.traces == traces, rebuilt.text == text,
              rebuilt.tendencyPrimary == tendencyPrimary, rebuilt.tendencyScore == tendencyScore else { return false }
        guard let constitution else { return true }
        if verifiedConstitution != nil { return true }
        // A current-revision but inconsistent result remains a corrupt record.
        // Old revisions must still contain structurally consistent finite rows,
        // but their answers must not be reinterpreted with today's question map.
        guard constitution.version == ConstitutionStandardScore.version,
              constitution.questionnaireRevision != ConstitutionStandardScore.questionnaireRevision,
              constitution.date.timeIntervalSince1970.isFinite, constitution.date <= savedAt,
              constitution.answers.count == ConstitutionStandardScore.Table.allCases.count,
              ConstitutionStandardScore.Table.allCases.allSatisfy({ table in
                  guard let values = constitution.answers[table] else { return false }
                  return values.count == table.count && values.allSatisfy { (1...5).contains($0) }
              }),
              constitution.results.count == ConstitutionStandardScore.Table.allCases.count,
              Set(constitution.results.map(\.table)).count == ConstitutionStandardScore.Table.allCases.count,
              constitution.results.allSatisfy({ row in
                  row.score.isFinite && (0...100).contains(row.score) &&
                  (row.table.count...row.table.count * 5).contains(row.raw)
              }) else { return false }
        return true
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
    public init(records: [PulseAssessmentSnapshot]) { version = 1; self.records = records }
    public var isValid: Bool {
        version == 1 && Set(records.map(\.id)).count == records.count && records.allSatisfy(\.isValid)
    }
    @discardableResult public mutating func save(_ value: PulseAssessmentSnapshot) -> Bool {
        guard isValid, value.isValid else { return false }
        if let prior = records.first(where: { $0.id == value.id }) { return prior == value }
        guard value.constitution == nil || value.verifiedConstitution != nil else { return false }
        records.append(value); return true
    }
    public mutating func remove(_ id: UUID) { records.removeAll { $0.id == id } }
}
