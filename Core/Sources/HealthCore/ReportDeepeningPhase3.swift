import Foundation

/// Build 89 线A：报告三期纯逻辑。
/// 月报归档清单（最近 6 个完整自然月逐月覆盖核对 + 本月至今单列）
/// 与导出历史（本机 PDF 导出记录整理）。
/// 口径同报告一、二期：完整日才进清单（今天未走完不计，本月只算到
/// 昨日）；无记录日不按零、不等于没发生；暂无不等于正常；只整理
/// 覆盖情况，不判断好坏、不作诊断、无合成总分。归档清单只核对
/// 本机已有记录，不生成新文件、不上传；导出历史只记时间、时段与
/// 文件大小，不含健康数值。
public enum ReportDeepeningPhase3 {

    // MARK: - 月报归档清单

    public enum ArchiveStatus: Equatable, Sendable {
        case ready, partial, missing
        public var label: String {
            switch self {
            case .ready: return "可归档"
            case .partial: return "部分"
            case .missing: return "暂无"
            }
        }
    }

    public struct MonthArchive: Identifiable, Equatable, Sendable {
        public let year: Int
        public let month: Int
        /// 是否完整自然月；本月至今为 false，不与整月比。
        public let isCompleteMonth: Bool
        public let sleepDays: Int
        public let stepsDays: Int
        public let restingDays: Int
        public let hrvDays: Int
        /// 把脉次数（只展示，不作归档门槛，没测不挡归档）。
        public let pulseCount: Int
        public let status: ArchiveStatus
        public let detailLine: String
        public var id: String { "\(year)-\(month)" }
        public var title: String {
            "\(year) 年 \(month) 月" + (isCompleteMonth ? "" : "（本月至今）")
        }
        public var line: String { "\(title)：\(status.label) · \(detailLine)" }
    }

    public struct ArchiveChecklist: Equatable, Sendable {
        /// 最近完整月，最新在前。
        public let months: [MonthArchive]
        /// 本月至今（完整日口径，算到昨日），单列不与整月比。
        public let currentMonth: MonthArchive
        public let summaryLine: String
        public let note: String
    }

    public static let archiveChecklistNote =
        "归档清单只核对本机已有记录的覆盖情况，不生成新文件、不上传；"
        + "没记录不等于没发生，暂无不等于正常。把脉次数只展示、不作归档门槛。"

    /// 单类日指标在一个完整月里至少需要的有记录天数（约半个月）。
    public static let minimumDaysPerCategory = 14
    /// 四类日指标里至少几类达标才算可归档。
    public static let minimumCategoriesForArchive = 3

    public static func monthlyArchiveChecklist(
        _ inputs: WeeklyHealthSummary.Inputs,
        now: Date,
        calendar: Calendar = .current,
        monthCount: Int = 6
    ) -> ArchiveChecklist {
        let todayStart = calendar.startOfDay(for: now)
        let currentMonthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: todayStart))
            ?? todayStart

        func monthArchive(start: Date, end: Date, isComplete: Bool) -> MonthArchive {
            let year = calendar.component(.year, from: start)
            let month = calendar.component(.month, from: start)
            func recordedDays(_ values: [WeeklyHealthSummary.DayValue]) -> Int {
                var days = Set<Date>()
                for value in values where value.value.isFinite && value.value > 0 {
                    let day = calendar.startOfDay(for: value.date)
                    if day >= start && day < end { days.insert(day) }
                }
                return days.count
            }
            let sleepDays = recordedDays(inputs.sleepHours)
            let stepsDays = recordedDays(inputs.steps)
            let restingDays = recordedDays(inputs.restingHeartRate)
            let hrvDays = recordedDays(inputs.hrvSDNN)
            let pulseCount = inputs.pulseSessions.filter {
                $0.date >= start && $0.date < end
            }.count
            let categories = [sleepDays, stepsDays, restingDays, hrvDays]
            let covered = categories.filter { $0 >= minimumDaysPerCategory }.count
            let status: ArchiveStatus
            if isComplete && covered >= minimumCategoriesForArchive {
                status = .ready
            } else if categories.contains(where: { $0 > 0 }) || pulseCount > 0 {
                status = .partial
            } else {
                status = .missing
            }
            let detail: String
            if status == .missing {
                detail = isComplete
                    ? "这个月暂无可读取记录，先不下结论；暂无不等于正常。"
                    : "本月完整日里暂无可读取记录；暂无不等于正常。"
            } else {
                detail = "睡眠 \(sleepDays) 天、步数 \(stepsDays) 天、"
                    + "静息心率 \(restingDays) 天、HRV \(hrvDays) 天、"
                    + "把脉 \(pulseCount) 次"
                    + (isComplete
                        ? "（四类日指标 \(covered) 类满 \(minimumDaysPerCategory) 天）。"
                        : "（算到昨日完整日，月底再归档）。")
            }
            return MonthArchive(
                year: year, month: month, isCompleteMonth: isComplete,
                sleepDays: sleepDays, stepsDays: stepsDays,
                restingDays: restingDays, hrvDays: hrvDays,
                pulseCount: pulseCount, status: status, detailLine: detail)
        }

        var months: [MonthArchive] = []
        for offset in 1...max(1, monthCount) {
            guard let start = calendar.date(
                byAdding: .month, value: -offset, to: currentMonthStart),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { continue }
            months.append(monthArchive(start: start, end: end, isComplete: true))
        }
        let current = monthArchive(
            start: currentMonthStart, end: todayStart, isComplete: false)

        let ready = months.filter { $0.status == .ready }.count
        let partial = months.filter { $0.status == .partial }.count
        let missing = months.filter { $0.status == .missing }.count
        var parts = ["最近 \(months.count) 个完整月：\(ready) 个可归档"]
        if partial > 0 { parts.append("\(partial) 个部分") }
        if missing > 0 { parts.append("\(missing) 个暂无") }
        return ArchiveChecklist(
            months: months, currentMonth: current,
            summaryLine: parts.joined(separator: "、")
                + "。本月还在进行，月底再归档。缺失不等于正常。",
            note: archiveChecklistNote)
    }

    // MARK: - 导出历史

    /// 一次本机 PDF 导出记录：只记时间、时段、文件名与大小，
    /// 不含任何健康数值。
    public struct ExportRecord: Codable, Equatable, Sendable {
        public let date: Date
        public let periodLabel: String
        public let fileName: String
        public let byteCount: Int?
        public init(date: Date, periodLabel: String,
                    fileName: String, byteCount: Int?) {
            self.date = date
            self.periodLabel = periodLabel
            self.fileName = fileName
            self.byteCount = byteCount
        }
    }

    public struct ExportHistory: Equatable, Sendable {
        public let totalCount: Int
        public let thisMonthCount: Int
        public let lastExportDate: Date?
        /// 距上次导出整天数；从未导出为 nil。
        public let daysSinceLastExport: Int?
        /// 最近几次导出逐行（最新在前，最多 5 行）。
        public let lines: [String]
        public let summaryLine: String
        public let note: String
    }

    public static let exportHistoryNote =
        "导出历史只记时间、时段与文件大小，不含健康数值，只存本机；"
        + "记录只说明生成过文件，不说明已分享或已保存到别处。"

    /// 本机最多保留的导出记录条数，超出丢最旧的。
    public static let exportHistoryLimit = 20

    /// 追加一条导出记录：最新在前、按上限截断。
    public static func appendingExportRecord(
        _ record: ExportRecord, to records: [ExportRecord]
    ) -> [ExportRecord] {
        Array((records + [record])
            .sorted { $0.date > $1.date }
            .prefix(exportHistoryLimit))
    }

    public static func encodeExportRecords(_ records: [ExportRecord]) -> String {
        guard let data = try? JSONEncoder().encode(records),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    /// 解析失败返回空数组；页面须明示读不出来不等于没导出过。
    public static func decodeExportRecords(_ text: String) -> [ExportRecord] {
        guard !text.isEmpty, let data = text.data(using: .utf8),
              let records = try? JSONDecoder().decode(
                [ExportRecord].self, from: data) else { return [] }
        return records.sorted { $0.date > $1.date }
    }

    public static func exportHistory(
        _ records: [ExportRecord],
        now: Date,
        calendar: Calendar = .current
    ) -> ExportHistory {
        let sorted = records.sorted { $0.date > $1.date }
        let monthStart = calendar.date(
            from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let thisMonth = sorted.filter { $0.date >= monthStart && $0.date <= now }.count
        let last = sorted.first?.date
        let daysSince = last.map {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0),
                to: calendar.startOfDay(for: now)).day ?? 0)
        }
        let summary: String
        if sorted.isEmpty {
            summary = "还没有在本机导出过 PDF 报告。导出后这里会留下记录，只存本机。"
        } else if let daysSince {
            let when = daysSince == 0 ? "今天" : "\(daysSince) 天前"
            summary = "本机共导出 \(sorted.count) 次，本月 \(thisMonth) 次，"
                + "上次导出在\(when)。"
        } else {
            summary = "本机共导出 \(sorted.count) 次，本月 \(thisMonth) 次。"
        }
        return ExportHistory(
            totalCount: sorted.count, thisMonthCount: thisMonth,
            lastExportDate: last, daysSinceLastExport: daysSince,
            lines: sorted.prefix(5).map { line(for: $0, calendar: calendar) },
            summaryLine: summary, note: exportHistoryNote)
    }

    private static func line(for record: ExportRecord, calendar: Calendar) -> String {
        let c = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute], from: record.date)
        func pad(_ value: Int?) -> String {
            let number = value ?? 0
            return number < 10 ? "0\(number)" : "\(number)"
        }
        var text = "\(c.year ?? 0)-\(pad(c.month))-\(pad(c.day)) "
            + "\(pad(c.hour)):\(pad(c.minute)) · \(record.periodLabel)"
        if let bytes = record.byteCount, bytes > 0 {
            text += " · " + sizeText(bytes)
        }
        return text
    }

    private static func sizeText(_ bytes: Int) -> String {
        if bytes < 1024 * 1024 {
            return "\(max(1, bytes / 1024)) KB"
        }
        let mb = Double(bytes) / 1024 / 1024
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return (formatter.string(from: NSNumber(value: mb)) ?? "\(mb)") + " MB"
    }
}
