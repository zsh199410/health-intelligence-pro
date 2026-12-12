import Foundation

/// Manual palpation observations, independent of camera or watch data.
/// No inferred organ assignment, syndrome or diagnosis.
public enum PulseTraditionalRecord {
    public enum Side: String, CaseIterable, Codable, Sendable { case left = "左腕", right = "右腕" }
    public enum Position: String, CaseIterable, Codable, Sendable { case cun = "寸", guan = "关", chi = "尺" }
    public enum Depth: String, CaseIterable, Codable, Sendable { case superficial = "浮", middle = "中", deep = "沉" }
    public enum Observer: String, CaseIterable, Codable, Sendable { case selfObservation = "本人观察", clinicianReport = "专业人员记录转录" }
    public enum Felt: String, CaseIterable, Codable, Sendable { case perceptible = "可感知", hardToFeel = "不易感知", unsure = "不确定" }
    public struct Site: Codable, Hashable, Sendable, Identifiable {
        public let side: Side
        public let position: Position
        public let depth: Depth
        public init(side: Side, position: Position, depth: Depth) {
            self.side = side; self.position = position; self.depth = depth
        }
        public var id: String { side.rawValue + position.rawValue + depth.rawValue }
        public static var all: [Site] {
            Side.allCases.flatMap { side in Position.allCases.flatMap { position in Depth.allCases.map { Site(side: side, position: position, depth: $0) } } }
        }
    }
    public struct Observation: Codable, Equatable, Sendable {
        public let felt: Felt?
        public let terms: [String]
        public let note: String
        public init?(felt: Felt?, terms: [String], note: String) {
            let allowed = Set(PulseKnowledge.entries.map(\.name))
            guard terms.allSatisfy({ allowed.contains($0) }),
                  felt != nil || !terms.isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self.felt = felt; self.terms = Array(Set(terms)).sorted(); self.note = String(note.prefix(500))
        }
    }
    public struct Palpation: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let date: Date
        public let observer: Observer
        public let sites: [Site: Observation]
        public init?(id: UUID = UUID(), date: Date, observer: Observer, sites: [Site: Observation]) {
            guard !sites.isEmpty, sites.count <= 18,
                  observer == .clinicianReport || sites.values.allSatisfy({ $0.terms.isEmpty }) else { return nil }
            self.id = id; self.date = date; self.observer = observer; self.sites = sites
        }
    }
    public enum Exam: String, CaseIterable, Codable, Sendable {
        case inspection = "望诊", listening = "闻诊", inquiry = "问诊", palpation = "切诊"
    }
    public struct FourExam: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let date: Date
        public let observer: Observer
        public let notes: [Exam: String]
        public let opticalRecordID: UUID?
        public let palpationRecordID: UUID?
        public let constitutionRecordID: UUID?
        public let professionalConclusion: String?
        public init?(id: UUID = UUID(), date: Date, observer: Observer, notes: [Exam: String],
                     opticalRecordID: UUID?, palpationRecordID: UUID?, constitutionRecordID: UUID? = nil,
                     professionalConclusion: String? = nil) {
            let filtered = notes.mapValues { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000)) }.filter { !$0.value.isEmpty }
            let conclusion = professionalConclusion.map { String($0.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000)) }.flatMap { $0.isEmpty ? nil : $0 }
            guard conclusion == nil || observer == .clinicianReport else { return nil }
            guard !filtered.isEmpty || opticalRecordID != nil || palpationRecordID != nil || constitutionRecordID != nil || conclusion != nil else { return nil }
            self.id = id; self.date = date; self.observer = observer; self.notes = filtered
            self.opticalRecordID = opticalRecordID; self.palpationRecordID = palpationRecordID
            self.constitutionRecordID = constitutionRecordID; self.professionalConclusion = conclusion
        }
    }
}
