import Foundation

/// GB/T 46939-2025, section 5 and Annex A, tables A.1–A.9.
/// This calculator consumes only answers transcribed from the official tables.
/// It does not reproduce question wording or derive answers from PPG.
public enum ConstitutionStandardScore {
    public static let version = "GB/T 46939-2025"
    public static let questionnaireRevision = "official-annex-a-20261212"
    public enum Table: Int, CaseIterable, Codable, Sendable {
        case balanced = 1, qi, yang, yin, phlegm, dampHeat, stasis, stagnation, special
        public var label: String {
            switch self {
            case .balanced: return "平和质"
            case .qi: return "气虚质"
            case .yang: return "阳虚质"
            case .yin: return "阴虚质"
            case .phlegm: return "痰湿质"
            case .dampHeat: return "湿热质"
            case .stasis: return "血瘀质"
            case .stagnation: return "气郁质"
            case .special: return "特禀质"
            }
        }
        public var count: Int { self == .balanced || self == .special ? 4 : 3 }
    }
    public enum ApplicableItem: Int, CaseIterable, Codable, Sendable { case a6item3 = 3, a6item4 = 4 }
    public enum Outcome: String, Codable, Sendable { case yes = "是", mostly = "基本是", tendency = "倾向是", no = "否" }
    public struct Result: Identifiable, Codable, Equatable, Sendable {
        public let table: Table
        public let raw: Int
        public let score: Double
        public let outcome: Outcome
        public var id: Int { table.rawValue }
    }
    public struct Record: Identifiable, Codable, Equatable, Sendable {
        public let id: UUID
        public let date: Date
        public let version: String
        public let questionnaireRevision: String?
        public let applicableItem: ApplicableItem
        public let answers: [Table: [Int]]
        public let results: [Result]
        public init?(id: UUID = UUID(), date: Date, applicableItem: ApplicableItem, answers: [Table: [Int]]) {
            guard let results = ConstitutionStandardScore.evaluate(answers) else { return nil }
            self.id = id; self.date = date; self.version = ConstitutionStandardScore.version
            self.questionnaireRevision = ConstitutionStandardScore.questionnaireRevision
            self.applicableItem = applicableItem; self.answers = answers; self.results = results
        }
    }
    /// Recompute persisted answers; never trust cached result rows or future dates.
    public static func verified(_ record: Record, through now: Date) -> Record? {
        guard record.version == version, record.questionnaireRevision == questionnaireRevision, record.date.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite, record.date <= now,
              let rebuilt = Record(id: record.id, date: record.date, applicableItem: record.applicableItem, answers: record.answers),
              rebuilt.results == record.results else { return nil }
        return rebuilt
    }
    /// Preserve old records without presenting their answers as a newly audited questionnaire.
    public static func partition(_ records: [Record], through now: Date) -> (verified: [Record], unverified: [Record]) {
        var valid: [Record] = [], old: [Record] = []
        for record in records {
            if let rebuilt = verified(record, through: now) { valid.append(rebuilt) }
            else { old.append(record) }
        }
        return (valid, old)
    }
    public static func latestVerified(_ records: [Record], through now: Date) -> Record? {
        records.compactMap { verified($0, through: now) }.max {
            $0.date == $1.date ? $0.id.uuidString < $1.id.uuidString : $0.date < $1.date
        }
    }
    /// Show all qualifying types, not an invented single dominant diagnosis.
    public static func highlighted(_ record: Record) -> [Result] {
        let yes = record.results.filter { $0.outcome == .yes || $0.outcome == .mostly }
        let selected = yes.isEmpty ? record.results.filter { $0.outcome == .tendency } : yes
        return selected.sorted { $0.score == $1.score ? $0.table.rawValue < $1.table.rawValue : $0.score > $1.score }
    }
    public static func evaluate(_ answers: [Table: [Int]]) -> [Result]? {
        var scores: [Table: (raw: Int, score: Double)] = [:]
        for table in Table.allCases {
            guard let values = answers[table], values.count == table.count, values.allSatisfy({ (1...5).contains($0) }) else { return nil }
            let raw = values.enumerated().map { index, value in table == .balanced && index > 0 ? 6 - value : value }.reduce(0, +)
            scores[table] = (raw, Double(raw - table.count) / Double(table.count * 4) * 100)
        }
        // The official tables repeat three identical items. Require consistency.
        guard let balanced = answers[.balanced], let qi = answers[.qi], let yang = answers[.yang], let stagnation = answers[.stagnation],
              balanced[1] == qi[0], balanced[2] == stagnation[0], balanced[3] == yang[2] else { return nil }
        let other = Table.allCases.filter { $0 != .balanced }.compactMap { scores[$0]?.score }
        return Table.allCases.compactMap { table in
            guard let value = scores[table] else { return nil }
            let outcome: Outcome
            if table == .balanced {
                if value.score >= 60 && other.allSatisfy({ $0 < 30 }) { outcome = .yes }
                else if value.score >= 60 && other.allSatisfy({ $0 < 40 }) { outcome = .mostly }
                else { outcome = .no }
            } else {
                outcome = value.score >= 40 ? .yes : value.score >= 30 ? .tendency : .no
            }
            return Result(table: table, raw: value.raw, score: value.score, outcome: outcome)
        }
    }
}
