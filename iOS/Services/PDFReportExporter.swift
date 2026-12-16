import Foundation
import UIKit
import HealthCore

@MainActor
enum PDFReportExporter {
    static func export(periodReport: PeriodHealthReport, readings: [String: MetricReading], sleep: SleepSummary?,
                       insights: [HealthInsight], failedMetricIDs: [String] = [],
                       weeklyLines: [String] = [], monthlyLines: [String] = []) throws -> URL {
        let generatedAt = Date()
        let stampFormatter = DateFormatter()
        stampFormatter.locale = Locale(identifier: "en_US_POSIX")
        stampFormatter.dateFormat = "yyyyMMdd-HHmm"
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("HealthReport-\(stampFormatter.string(from: generatedAt)).pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let data = renderer.pdfData { context in
            let margin: CGFloat = 42
            var cursor: CGFloat = 48
            var pageNumber = 0
            func beginPage() {
                context.beginPage()
                pageNumber += 1
                cursor = 48
                let footer = "健康中枢 · 个人健康摘要 · 第 \(pageNumber) 页 · 本机生成，未上传"
                (footer as NSString).draw(
                    in: CGRect(x: margin, y: 812, width: 595 - margin * 2, height: 14),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 8),
                                     .foregroundColor: UIColor.gray])
            }
            beginPage()
            func draw(_ text: String, size: CGFloat, bold: Bool = false, tint: UIColor = .black) {
                let font: UIFont = bold ? .boldSystemFont(ofSize: size) : .systemFont(ofSize: size)
                let style = NSMutableParagraphStyle(); style.lineBreakMode = .byWordWrapping
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: tint, .paragraphStyle: style
                ]
                let maxWidth = 595 - margin * 2
                let bounds = (text as NSString).boundingRect(
                    with: CGSize(width: maxWidth, height: 1200),
                    options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                let requiredHeight = max(ceil(bounds.height), size + 4)
                if cursor + requiredHeight > 800 {
                    beginPage()
                }
                (text as NSString).draw(in: CGRect(x: margin, y: cursor, width: maxWidth, height: requiredHeight + 3),
                                        withAttributes: attributes)
                cursor += requiredHeight + 10
            }
            draw("健康中枢 · 个人健康摘要", size: 22, bold: true)
            draw("生成于 \(generatedAt.formatted(date: .complete, time: .shortened)) · 来自本机 HealthKit 记录", size: 10)
            draw("导出完整性清单", size: 16, bold: true)
            let periodWithData = periodReport.rows.filter { $0.result != "暂无可读取记录" && $0.result != "读取失败" }.count
            draw("· 时段报告：\(periodReport.rows.count) 项中 \(periodWithData) 项有记录", size: 11)
            draw("· 周报小结（近7天）：\(weeklyLines.isEmpty ? "未纳入" : "已纳入")", size: 11)
            draw("· 月报小结（近30天）：\(monthlyLines.isEmpty ? "未纳入" : "已纳入")", size: 11)
            draw("· 最近记录快照：\(HealthCatalog.all.count) 项指标中 \(readings.count) 项有记录，\(failedMetricIDs.count) 项读取失败", size: 11)
            draw("· 本地规则解读：\(insights.count) 条", size: 11)
            draw("缺失或读取失败的项目在下文逐项列明；缺失不等于正常，读取失败不等于没有记录。", size: 10)
            cursor += 8
            draw("时段报告 · Apple 健康日统计", size: 16, bold: true)
            draw(periodReport.rangeText, size: 11)
            for row in periodReport.rows {
                draw("\(row.name) · \(row.result) · \(row.detail)", size: 11)
            }
            if !weeklyLines.isEmpty {
                beginPage()
                draw("周报小结 · 近7天", size: 16, bold: true)
                draw("数据来源：本机 Apple 健康与本机把脉档案；缺失项目逐项列明，缺失不等于正常。", size: 10)
                for line in weeklyLines.dropFirst() {
                    draw(line, size: 11)
                }
                cursor += 8
            }
            if !monthlyLines.isEmpty {
                beginPage()
                draw("月报小结 · 近30天", size: 16, bold: true)
                draw("数据来源：本机 Apple 健康与本机把脉档案；缺失项目逐项列明，缺失不等于正常。", size: 10)
                for line in monthlyLines.dropFirst() {
                    draw(line, size: 11)
                }
                cursor += 8
            }
            draw("最近记录快照（独立于上述统计时段）", size: 16, bold: true)
            if let earliest = readings.values.map(\.recordedAt).min() {
                draw("快照范围：\(earliest.formatted(date: .abbreviated, time: .shortened)) – \(generatedAt.formatted(date: .abbreviated, time: .shortened))", size: 10)
            } else {
                draw("快照范围：没有可用记录", size: 10)
            }
            draw("仅供个人健康趋势整理，不用于医学诊断、急救决策或代替专业建议。", size: 10)
            cursor += 8
            draw("主要健康指标", size: 16, bold: true)
            if readings.isEmpty { draw("暂无可读取数据。", size: 12) }
            for metric in HealthCatalog.all {
                guard let value = readings[metric.id] else { continue }
                draw("\(metric.name)：\(metric.display(value.value)) \(value.unit)  [\(value.recordedAt.formatted(date: .abbreviated, time: .shortened))]  \(value.source)", size: 11)
            }
            let missing = HealthCatalog.all.filter { readings[$0.id] == nil && !failedMetricIDs.contains($0.id) }
            if !missing.isEmpty {
                draw("缺失的指标（共 \(missing.count) 项，没有可用记录）", size: 13, bold: true)
                draw("没有可用记录不代表指标正常，可能是未授权、未测量或设备不支持。HealthKit 读取为空不能据此推断授权状态。", size: 10)
                for metric in missing { draw("· \(metric.name)", size: 11) }
            }
            if !failedMetricIDs.isEmpty {
                draw("读取失败（共 \(failedMetricIDs.count) 项）", size: 13, bold: true)
                draw("读取过程出错，请重试；失败不等于没有记录。", size: 10)
                for id in failedMetricIDs {
                    draw("· \(HealthCatalog.byID[id]?.name ?? id)", size: 11)
                }
            }
            cursor += 10
            if let sleep, sleep.totalAsleepMinutes > 0 {
                draw("睡眠分期记录：\(sleep.totalAsleepMinutes / 60) 小时 \(sleep.totalAsleepMinutes % 60) 分", size: 13, bold: true)
            }
            draw("本地规则解读", size: 16, bold: true)
            if insights.isEmpty {
                draw("暂无观察。戴表记录几天、把脉测几次后，这里会给出变化提示；暂无观察不等于一切正常。", size: 11)
            }
            for item in insights {
                draw(item.title, size: 12, bold: true)
                draw(item.body, size: 11)
            }
            cursor += 6
            draw("免责声明：此报告不预测疾病风险。数据缺失不代表指标正常，智能分析不是医嘱。", size: 10)
        }
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var finalURL = destination
        try? finalURL.setResourceValues(values)
        return destination
    }
}
