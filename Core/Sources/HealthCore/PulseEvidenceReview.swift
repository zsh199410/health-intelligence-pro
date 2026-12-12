import Foundation

/// Evidence-linked explanations. Source classes cannot be converted to each
/// other; this engine never generates a TCM pulse, organ disease or diagnosis.
public enum PulseEvidenceReview {
    public enum Source: String, Codable, Sendable {
        case optical = "手机光学", watch = "Apple Watch", healthKit = "其他或未识别健康来源"
        case questionnaire = "国标问卷", manual = "本人观察", professional = "专业资料转录", theory = "传统理论"
    }
    /// A user-editable device/source name is not device identity. Match the
    /// conservative model/manufacturer policy used by existing pulse adapters.
    public static func healthSource(deviceModel: String?, manufacturer: String?, manuallyEntered: Bool) -> Source {
        guard !manuallyEntered, manufacturer == "Apple Inc.",
              deviceModel == "Watch" || deviceModel == "Apple Watch" else { return .healthKit }
        return .watch
    }
    public struct Finding: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let detail: String
        public let source: Source
        public let start: Date
        public let end: Date
        public let evidenceIDs: [UUID]
        public let boundary: String
    }
    public struct HealthObservation: Equatable, Sendable {
        public let id: UUID
        public let name: String
        public let value: String
        public let source: Source
        public let sourceLabel: String
        public let start: Date
        public let end: Date
        public init(id: UUID, name: String, value: String, source: Source, sourceLabel: String, start: Date, end: Date) {
            self.id = id; self.name = name; self.value = value; self.source = source; self.sourceLabel = sourceLabel; self.start = start; self.end = end
        }
    }
    public static func findings(assessment: PulseAssessment, evidence: [PulseAssessmentEvidence],
        history: [PulseArchive.Entry], constitution: ConstitutionStandardScore.Record?, constitutionHistory: [ConstitutionStandardScore.Record],
        health: [HealthObservation], fourExam: [PulseTraditionalRecord.FourExam], palpations: [PulseTraditionalRecord.Palpation], through now: Date) -> [Finding] {
        guard now.timeIntervalSince1970.isFinite, now >= assessment.date else { return [] }
        var output: [Finding] = []
        for (index, round) in assessment.rounds.enumerated() {
            let matches = evidence.filter { $0.round == round }
            let item = matches.count == 1 ? matches[0] : PulseAssessmentEvidence(round: round, entries: [])
            output.append(.init(id: "optical-\(index)", title: "本次第 \(index + 1) 轮测到了什么", detail: PulseSignalAvailability(item).textLines.joined(separator: "\n"),
                source: .optical, start: round.start, end: round.end, evidenceIDs: item.recordID.map { [$0] } ?? [], boundary: "采集质量与每项指标分别评估；没有医学准确性或传统脉象认证。"))
        }
        if let comparison = PulseHistoryComparison.compare(assessment, entries: history), let first = assessment.rounds.first {
            output.append(.init(id: "optical-history", title: "与近期同手同通道记录相比",
                detail: "此前 \(comparison.days) 个独立日的日中位数再取中位数为 \(format(comparison.medianRate)) 次/分，本次相差 \(format(comparison.difference)) 次/分。历史范围 \(dateText(comparison.first)) – \(dateText(comparison.last))。",
                source: .optical, start: first.start, end: assessment.date, evidenceIDs: comparison.priorIDs,
                boundary: "仅比较过去30天、相同时长±2秒、同手同通道且不重叠记录；旧档没有机型、曝光或姿势证据，差值不说明改善或恶化。"))
        }
        if let constitution, ConstitutionStandardScore.verified(constitution, through: now) != nil {
            let confirmed = ConstitutionGuidance.confirmed(constitution), tendencies = ConstitutionGuidance.tendencies(constitution)
            let confirmedNames: String = confirmed.isEmpty ? "无" : confirmed.map { $0.table.label }.joined(separator: "、")
            let tendencyNames: String = tendencies.isEmpty ? "无" : tendencies.map { $0.table.label }.joined(separator: "、")
            output.append(.init(id: "constitution", title: "问卷支持的体质特征",
                detail: "达到判定条件：\(confirmedNames)；倾向：\(tendencyNames)",
                source: .questionnaire, start: constitution.date, end: constitution.date, evidenceIDs: [constitution.id],
                boundary: "回顾近一年感受的自填问卷；独立于本次PPG。兼夹与倾向均保留，分数不是患病概率。"))
            let prior = ConstitutionStandardScore.latestVerified(constitutionHistory.filter { $0.date < constitution.date && $0.id != constitution.id }, through: constitution.date)
            if let prior {
                let changes = PulseHistoryComparison.constitutionChanges(current: constitution, previous: prior)
                if !changes.isEmpty {
                    output.append(.init(id: "constitution-change", title: "与上次同版本问卷相比",
                        detail: changes.map { "\($0.table.label)：\(format($0.before)) → \(format($0.after)) 分（\($0.previousOutcome.rawValue) → \($0.currentOutcome.rawValue)）" }.joined(separator: "\n"),
                        source: .questionnaire, start: prior.date, end: constitution.date, evidenceIDs: [prior.id, constitution.id],
                        boundary: "两次近一年回顾窗口可能重叠；变化可受回忆和作答影响，不能据此证明短期治疗效果或体质逆转。"))
                }
            }
        }
        let validHealth = health.filter { item in
            [.watch, .healthKit].contains(item.source) && item.start.timeIntervalSince1970.isFinite && item.end.timeIntervalSince1970.isFinite &&
                item.start <= item.end && item.end <= assessment.date && !item.sourceLabel.isEmpty && !item.value.isEmpty
        }
        for item in validHealth where validHealth.filter({ $0.id == item.id }).count == 1 {
            let overlap = assessment.relation(start: item.start, end: item.end, recentHours: 24) == .overlap
            output.append(.init(id: "health-" + item.id.uuidString, title: item.name + "：" + item.value,
                detail: item.sourceLabel + (overlap ? "；与本次采集时段有交集。" : "；独立时段记录。"), source: item.source, start: item.start, end: item.end, evidenceIDs: [item.id],
                boundary: "时段交集不等于逐搏配对或相互验证；不将其他来源自动标成 Apple Watch。"))
        }
        let ids = Set(evidence.filter { assessment.rounds.contains($0.round) }.compactMap(\.recordID))
        for record in fourExam where record.date.timeIntervalSince1970.isFinite && record.date <= now && record.opticalRecordID.map(ids.contains) == true && fourExam.filter({ $0.id == record.id }).count == 1 {
            guard let valid = PulseTraditionalRecord.FourExam(id: record.id, date: record.date, observer: record.observer, notes: record.notes, opticalRecordID: record.opticalRecordID, palpationRecordID: record.palpationRecordID, constitutionRecordID: record.constitutionRecordID, professionalConclusion: record.professionalConclusion), valid == record else { continue }
            var linked = [record.id] + (record.opticalRecordID.map { [$0] } ?? [])
            var detail = PulseTraditionalRecord.Exam.allCases.map { $0.rawValue + "：" + (record.notes[$0] ?? "未记录") }
            if let conclusion = record.professionalConclusion { detail.append("专业人员原文转录：" + conclusion) }
            if let id = record.palpationRecordID {
                let matches = palpations.filter { $0.id == id && $0.date.timeIntervalSince1970.isFinite && $0.date <= record.date }
                if matches.count == 1, let p = matches.first,
                   let rebuilt = PulseTraditionalRecord.Palpation(id: p.id, date: p.date, observer: p.observer, sites: p.sites), rebuilt == p,
                   p.sites.values.allSatisfy({ PulseTraditionalRecord.Observation(felt: $0.felt, terms: $0.terms, note: $0.note) == $0 }) {
                    linked.append(id)
                    detail.append("人工切诊 \(p.sites.count)/18 位，来源：\(p.observer.rawValue)；\(dateText(p.date))。")
                } else { detail.append("关联切诊缺失或无效，不补入其他记录。") }
            }
            if let id = record.constitutionRecordID {
                let linkedQuestions = constitutionHistory.filter { $0.id == id }
                if linkedQuestions.count == 1, ConstitutionStandardScore.verified(linkedQuestions[0], through: record.date) != nil { linked.append(id) }
                else { detail.append("该四诊关联问卷缺失或版本无效，不替换为最新问卷。") }
            }
            output.append(.init(id: "four-" + record.id.uuidString, title: "明确关联的四诊资料", detail: detail.joined(separator: "\n"),
                source: record.observer == .clinicianReport ? .professional : .manual, start: record.date, end: record.date, evidenceIDs: linked,
                boundary: "来源为用户标记；转录结论未经App核实。传统脏腑与脉象术语只作为原资料，不转成自动诊断。"))
        }
        return output
    }
    private static func dateText(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }
    private static func format(_ value: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value) }
    public static func textLines(_ findings: [Finding]) -> [String] {
        var lines: [String] = []
        for finding in findings {
            let source = "来源：\(finding.source.rawValue) · \(dateText(finding.start)) – \(dateText(finding.end))"
            let ids = finding.evidenceIDs.map { $0.uuidString }.joined(separator: "、")
            lines += [finding.title, finding.detail, source, "证据ID：" + ids, finding.boundary]
        }
        return lines
    }
}
