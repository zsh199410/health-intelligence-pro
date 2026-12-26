import Foundation

/// Report rows use only the archived optical measurement and accepted references.
public struct PulseReportContent: Equatable, Sendable {
    public let title: String
    public let sections: [Section]
    public struct Section: Equatable, Sendable {
        public let title: String
        public let lines: [String]
    }
    public init(entry: PulseArchive.Entry) {
        title = "把脉观测报告"
        let o = entry.optical
        let fmt: (Double) -> String = { String(format: "%.1f", locale: Locale(identifier: "zh_CN"), $0) }
        let dates = DateFormatter()
        dates.locale = Locale(identifier: "zh_CN")
        dates.dateStyle = .medium; dates.timeStyle = .medium
        var result = [Section(title: "光学测量", lines: [
            "记录 ID：\(entry.id.uuidString)",
            "采集：\(dates.string(from: o.start)) – \(dates.string(from: o.end))",
            "脉率：\(fmt(o.rate)) 次/分",
            "测量手（本人标记）：\(o.hand?.rawValue ?? "未标记")",
            "实际窗口：\(fmt(o.end.timeIntervalSince(o.start))) 秒",
            "峰数：\(o.peakCount)；峰间距变异系数：\(fmt(o.coefficientOfVariation * 100))%",
            "分析通道：\(o.channel)；指尖覆盖：\(fmt(o.coverage * 100))%"
        ])]
        if let wave = entry.waveform {
            result.append(Section(title: "波形摘要", lines: ["\(wave.frameCount) 帧；\(fmt(wave.duration)) 秒", "所选通道亮度范围：\(String(format: "%.3f", wave.minimum))–\(String(format: "%.3f", wave.maximum))"]))
        } else { result.append(Section(title: "波形摘要", lines: ["未保存，不补造波形。"])) }
        if let features = entry.signalFeatures {
            var lines = [
                "有效连续峰间距：\(features.intervalsSeconds.count) 个",
                "中位间期：\(fmt(features.medianMilliseconds)) 毫秒",
                "间期范围：\(fmt(features.minimumMilliseconds))–\(fmt(features.maximumMilliseconds)) 毫秒",
                "连续分析段：\(fmt(features.segmentDuration)) 秒",
                "段内间期变异系数：\(fmt(features.coefficientOfVariation * 100))%"
            ]
            if let fraction = features.coverage(of: o.end.timeIntervalSince(o.start)) {
                lines.append("连续分析段占采集窗口：\(fmt(fraction * 100))%")
            }
            lines.append("仅描述通过门禁的光学分析段，不反映所有搏动；不等同于 HRV、脉力或中医脉象。")
            result.append(Section(title: "脉搏信号特征", lines: lines))
        }
        if let trace = entry.trace {
            result.append(Section(title: "原始亮度序列", lines: ["\(trace.points.count) 个实际采样点；\(trace.channel) 通道；保留时间断点。App 内可回看，PDF 附实际光学曲线，文本仅提供摘要。"]))
        }
        if let session = entry.session, session.phase == .summary {
            let labels: [(PulseMeasurementSession.Metric, String, String)] = [
                (.heartRate, "心率", "次/分"), (.hrvSDNN, "HRV SDNN", "毫秒"),
                (.oxygenSaturation, "血氧", "%"), (.respiratoryRate, "呼吸频率", "次/分")
            ]
            var lines: [String] = []
            for (metric, name, unit) in labels {
                if let r = session.baseline[metric], r.status == .synchronized, let s = r.sample {
                    lines.append("\(name)：\(fmt(s.value)) \(unit) · \(s.sourceLabel) · \(dates.string(from: s.end))")
                } else { lines.append("\(name)：无本次有效样本") }
            }
            result.append(Section(title: "手表基线", lines: lines))
            if let delta = session.opticalECGDifference, let ecg = session.ecg.sample {
                var lines = ["ECG 平均心率：\(fmt(ecg.value)) 次/分", "\(ecg.sourceLabel) · \(dates.string(from: ecg.start)) – \(dates.string(from: ecg.end))", "光学与 ECG 绝对差：\(fmt(delta)) 次/分"]
                if let category = entry.ecgClassification { lines.append("Apple 记录分类：\(category)") }
                if delta > 3 { lines.append("超过实验复测阈值 3 次/分，建议静息后复测。") }
                result.append(Section(title: "独立 ECG 对照", lines: lines))
            } else { result.append(Section(title: "独立 ECG 对照", lines: ["无本次有效 ECG，不计算差值。"])) }
            result.append(Section(title: "完整性", lines: [session.hasCompleteComparison ? "本次流程所需数据齐全。" : "部分项目缺失或已跳过。"]))
        } else { result.append(Section(title: "联合对照", lines: ["独立光学记录，没有已完成的联合流程。"])) }
        result.append(Section(title: "测量局限", lines: [
            "分步测量不等于同时或逐搏同步；差值不是医学准确性认证。",
            "短时光学记录不输出 HRV、PRV 或压力评分。",
            "光学脉搏不是寸关尺切诊，不推断中医体质或疾病；无数据不代表正常或异常。"
        ]))
        sections = result
    }
    public var text: String {
        ([title] + sections.flatMap { [$0.title] + $0.lines }).joined(separator: "\n")
    }
}
