import Foundation

/// Assembles only explicitly selected records. Deleted or mismatched references
/// are never replaced with the latest record or a synthesized diagnosis.
public struct PulseTCMReportContent: Equatable, Sendable {
    public struct Section: Equatable, Sendable {
        public let title: String
        public let lines: [String]
    }
    public let title = "中医脉诊与四诊资料报告"
    public let sections: [Section]
    public init(record: PulseTraditionalRecord.FourExam, optical: PulseArchive.Entry?,
                palpation: PulseTraditionalRecord.Palpation?, constitution: ConstitutionStandardScore.Record?) {
        let fmt: (Double) -> String = { String(format: "%.2f", locale: Locale(identifier: "zh_CN"), $0) }
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "zh_CN"); dates.dateStyle = .medium; dates.timeStyle = .medium
        var output = [Section(title: "资料来源", lines: [
            "报告关联 ID：\(record.id.uuidString)",
            "记录时间：\(dates.string(from: record.date))",
            "四诊资料来源（用户标记）：\(record.observer.rawValue)",
            "各项为独立记录，关联不等于同期测量或诊断一致。"
        ])]
        output.append(Section(title: "望闻问切", lines: PulseTraditionalRecord.Exam.allCases.map {
            "\($0.rawValue)：\(record.notes[$0] ?? "未记录")"
        }))
        if record.observer == .clinicianReport, let conclusion = record.professionalConclusion {
            output.append(Section(title: "专业人员结论转录 · 未独立核验", lines: [conclusion]))
        }
        if let id = record.palpationRecordID {
            if let palpation, palpation.id == id {
                var lines = ["记录时间：\(dates.string(from: palpation.date))",
                             "来源（用户标记）：\(palpation.observer.rawValue)",
                             "已记录位置：\(palpation.sites.count)/18"]
                for site in PulseTraditionalRecord.Site.all {
                    guard let value = palpation.sites[site] else {
                        lines.append("\(site.id)：未记录"); continue
                    }
                    var parts = [value.felt?.rawValue ?? "未填写指下感受"]
                    if palpation.observer == .clinicianReport && !value.terms.isEmpty {
                        parts.append("转录脉象：" + value.terms.joined(separator: "、"))
                    }
                    if !value.note.isEmpty { parts.append(value.note) }
                    lines.append("\(site.id)：" + parts.joined(separator: "；"))
                }
                output.append(Section(title: "寸关尺 · 浮中沉", lines: lines))
            } else { output.append(Section(title: "人工切诊", lines: ["关联记录已移除或无法读取；不自动补入其他记录。"])) }
        } else { output.append(Section(title: "人工切诊", lines: ["未关联。"])) }

        if let id = record.opticalRecordID {
            if let optical, optical.id == id {
                output += PulseReportContent(entry: optical).sections.map {
                    Section(title: "光学 · " + $0.title, lines: $0.lines)
                }
            } else { output.append(Section(title: "光学脉搏", lines: ["关联记录已移除或无法读取；不自动补入其他记录。"])) }
        } else { output.append(Section(title: "光学脉搏", lines: ["未关联。"])) }
        if let id = record.constitutionRecordID {
            if let constitution, constitution.id == id,
               let verified = ConstitutionStandardScore.verified(constitution, through: record.date) {
                let calculated = verified.results
                let lines = [constitution.version, "问卷录入时间：\(dates.string(from: constitution.date))", "按标准表格录入的原始等级重新计算，不由脉率推断。"] + calculated.map {
                    "\($0.table.label)：原始分 \($0.raw)，转化分 \(fmt($0.score))，\($0.outcome.rawValue)"
                }
                output.append(Section(title: "九种体质 · 问卷计分", lines: lines))
            } else { output.append(Section(title: "九种体质", lines: ["关联记录已移除、题目版本未核验或无法重新计分；旧档保留，请重新填写现行问卷。"])) }
        } else { output.append(Section(title: "九种体质", lines: ["未关联。"])) }
        output.append(Section(title: "解读边界", lines: [
            "本报告是资料汇总，不提供自动辨证、疾病、器官功能或处方结论。",
            "本人观察、专业人员结论转录、光学信号和问卷计分均有独立来源；专业人员转录内容未由 App 核实。",
            "无记录不表示正常或异常；持续或明显不适请就医。"
        ]))
        sections = output
    }
    public var text: String {
        ([title] + sections.flatMap { ["", $0.title] + $0.lines }).joined(separator: "\n")
    }
}
