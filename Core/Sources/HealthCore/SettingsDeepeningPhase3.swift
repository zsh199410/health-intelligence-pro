import Foundation

/// Build 89 线B：设置页三期纯逻辑。
/// 提醒时段建议 / 数据保留自检。
/// 口径：建议只按用户自己记日志的时段习惯推算，不自动改任何开关；
/// 样本不足明说先不推荐，不硬凑一个时刻；推荐时刻落在安静时段时
/// 顺延到安静时段结束并明示。自检只陈述现状与可处理项，
/// 不新增自动删除；没记录不等于没有发生，读取失败与无记录分开说。
public enum SettingsDeepeningPhase3 {

    // MARK: - 提醒时段建议

    public struct ReminderSuggestion: Equatable, Sendable {
        /// 近 90 天（含今天）纳入统计的日志条数。
        public let sampleCount: Int
        /// 记录最多的时段名；样本不足为 nil，并列取较早时段。
        public let mainPeriodName: String?
        /// 主时段占全部样本的比例（0–1）；样本不足为 nil。
        public let mainPeriodShare: Double?
        /// 建议的提醒整点小时（0–23）；样本不足为 nil。
        public let suggestedHour: Int?
        /// 建议时刻是否因落在安静时段而顺延。
        public let adjustedForQuietHours: Bool
        /// 未来时间戳被排除的日志条数。
        public let futureExcluded: Int
        public let detailLine: String
    }

    private static let periodNames = ["凌晨", "上午", "下午", "晚上"]
    /// 低于这个条数看不出时段习惯，先不推荐。
    public static let minimumSampleCount = 6

    /// 按近 90 天日志的记录时段推荐提醒时刻：
    /// 主时段内记录小时的中位数为建议整点；
    /// 落在安静时段则顺延到安静时段结束小时。
    /// 只给建议，不改开关、不申请系统通知权限。
    public static func reminderSuggestion(
        entries: [JournalEntry],
        preferences: NotificationPreferences,
        now: Date,
        calendar: Calendar = .current
    ) -> ReminderSuggestion {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -89, to: today) ?? today
        let inWindow = valid.filter { $0.timestamp >= windowStart }
        let sampleCount = inWindow.count

        guard sampleCount >= minimumSampleCount else {
            return ReminderSuggestion(
                sampleCount: sampleCount,
                mainPeriodName: nil,
                mainPeriodShare: nil,
                suggestedHour: nil,
                adjustedForQuietHours: false,
                futureExcluded: futureExcluded,
                detailLine: "近 90 天日志只有 \(sampleCount) 条，还看不出你通常在什么时段记录，先不推荐具体时刻；记满 \(minimumSampleCount) 条后再看。")
        }

        var periodCounts = [0, 0, 0, 0]
        var periodHours: [[Int]] = [[], [], [], []]
        for entry in inWindow {
            let hour = calendar.component(.hour, from: entry.timestamp)
            let period = min(max(hour / 6, 0), 3)
            periodCounts[period] += 1
            periodHours[period].append(hour)
        }
        var mainPeriod = 0
        for period in 1..<4 where periodCounts[period] > periodCounts[mainPeriod] {
            mainPeriod = period
        }
        let share = Double(periodCounts[mainPeriod]) / Double(sampleCount)
        let sortedHours = periodHours[mainPeriod].sorted()
        let middle = sortedHours.count / 2
        let medianHour: Int
        if sortedHours.count % 2 == 1 {
            medianHour = sortedHours[middle]
        } else {
            medianHour = (sortedHours[middle - 1] + sortedHours[middle] + 1) / 2
        }

        var suggestedHour = medianHour
        var adjusted = false
        if preferences.isQuiet(hour: medianHour) {
            suggestedHour = preferences.quietEndHour
            adjusted = true
        }

        let sharePercent = Int((share * 100).rounded())
        var detail = "近 90 天 \(sampleCount) 条日志里，\(sharePercent)% 记在\(periodNames[mainPeriod])，建议把提醒放在 \(suggestedHour):00 前后。"
        if adjusted {
            detail += "你常记录的 \(medianHour):00 落在安静时段内，已顺延到安静时段结束的 \(suggestedHour):00。"
        }
        if preferences.enabledCount == 0 {
            detail += "三类提醒目前都关着，开启后这个建议才用得上。"
        }
        detail += "只是按你的记录习惯推荐，不会自动改开关；偏好只保存在本机，实际送达仍受系统通知权限与勿扰模式影响。"

        return ReminderSuggestion(
            sampleCount: sampleCount,
            mainPeriodName: periodNames[mainPeriod],
            mainPeriodShare: share,
            suggestedHour: suggestedHour,
            adjustedForQuietHours: adjusted,
            futureExcluded: futureExcluded,
            detailLine: detail)
    }

    // MARK: - 数据保留自检

    public struct RetentionCheckRow: Equatable, Sendable {
        public let title: String
        public let statusText: String
        public let detail: String
        /// 是否建议用户看一下；只是提示，不代表数据有问题。
        public let needsAttention: Bool

        public init(title: String, statusText: String,
                    detail: String, needsAttention: Bool) {
            self.title = title
            self.statusText = statusText
            self.detail = detail
            self.needsAttention = needsAttention
        }
    }

    public struct RetentionSelfCheck: Equatable, Sendable {
        public let rows: [RetentionCheckRow]
        public let attentionCount: Int
        public let summaryText: String
    }

    /// 临时文件达到这个量才提示可清理（100 MB）。
    public static let cleanableAttentionBytes: Int64 = 100 * 1024 * 1024
    /// 日志超过这个天数没新增才提示（90 天）。
    public static let journalStaleDays = 90
    /// 超过这个天数没成功刷新才提示（7 天）。
    public static let refreshStaleDays = 7

    /// 把保留策略落到当前实际状态：日志、指标覆盖、临时文件、刷新新鲜度。
    /// 只陈述与提示，不删除任何数据；cleanableBytes 为 nil 表示存储还在盘点。
    public static func retentionSelfCheck(
        journalCount: Int,
        oldestJournalAt: Date?,
        newestJournalAt: Date?,
        recordedMetricCount: Int,
        readFailedMetricCount: Int,
        cleanableBytes: Int64?,
        lastRefreshedAt: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> RetentionSelfCheck {
        var rows: [RetentionCheckRow] = []

        // 健康日志
        if journalCount <= 0 {
            rows.append(RetentionCheckRow(
                title: "健康日志",
                statusText: "暂无日志",
                detail: "还没有记过日志；没记不等于没有发生。记下后保留到你手动清空，不会自动过期。",
                needsAttention: false))
        } else {
            let newestDays = newestJournalAt.map {
                max(0, calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: $0),
                    to: calendar.startOfDay(for: now)).day ?? 0)
            }
            let stale = (newestDays ?? 0) > journalStaleDays
            var detail = "保留到你手动清空，不会自动过期。"
            if let oldestJournalAt {
                let oldestDays = max(0, calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: oldestJournalAt),
                    to: calendar.startOfDay(for: now)).day ?? 0)
                detail = "最早一条是 \(oldestDays) 天前记的；" + detail
            }
            if let newestDays {
                detail += newestDays == 0
                    ? "最近一条是今天记的。"
                    : "最近一条是 \(newestDays) 天前记的。"
            }
            if stale {
                detail += "超过 \(journalStaleDays) 天没新增，想继续记录时随时可以记一条；不记也不会被自动删除。"
            }
            rows.append(RetentionCheckRow(
                title: "健康日志",
                statusText: "\(journalCount) 条",
                detail: detail,
                needsAttention: stale))
        }

        // 指标覆盖
        if readFailedMetricCount > 0 {
            rows.append(RetentionCheckRow(
                title: "指标覆盖",
                statusText: "\(readFailedMetricCount) 项读取失败",
                detail: "另有 \(recordedMetricCount) 项有记录。读取失败是本轮查询出错，与暂无记录不是一回事，可在上方重新读取健康记录。",
                needsAttention: true))
        } else {
            rows.append(RetentionCheckRow(
                title: "指标覆盖",
                statusText: "\(recordedMetricCount) 项有记录",
                detail: "本轮没有读取失败的指标；暂无记录的项目可能是手表未产生数据，也可能是未授权读取，系统不允许 App 区分。",
                needsAttention: false))
        }

        // 临时文件
        if let cleanableBytes {
            if cleanableBytes <= 0 {
                rows.append(RetentionCheckRow(
                    title: "临时文件",
                    statusText: "无可清理",
                    detail: "导出的报告、备份与下载的安装包等临时产物目前没有占用空间。",
                    needsAttention: false))
            } else {
                let large = cleanableBytes >= cleanableAttentionBytes
                rows.append(RetentionCheckRow(
                    title: "临时文件",
                    statusText: "可清理 \(sizeText(cleanableBytes))",
                    detail: "是导出的报告、备份与下载的安装包等临时产物，可在下方「本机存储」清理，需要时重新生成或下载；健康日志与把脉档案不在清理范围内。",
                    needsAttention: large))
            }
        } else {
            rows.append(RetentionCheckRow(
                title: "临时文件",
                statusText: "盘点中",
                detail: "正在盘点本机存储，盘点完这里会显示可清理的临时文件大小。",
                needsAttention: false))
        }

        // 刷新新鲜度
        if let lastRefreshedAt {
            let days = max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: lastRefreshedAt),
                to: calendar.startOfDay(for: now)).day ?? 0)
            if days > refreshStaleDays {
                rows.append(RetentionCheckRow(
                    title: "数据刷新",
                    statusText: "\(days) 天前刷新",
                    detail: "超过 \(refreshStaleDays) 天没有成功刷新，页面上的覆盖与新鲜度可能不是最新状态，可在上方重新读取健康记录。",
                    needsAttention: true))
            } else {
                rows.append(RetentionCheckRow(
                    title: "数据刷新",
                    statusText: days == 0 ? "今天已刷新" : "\(days) 天前刷新",
                    detail: "覆盖一览按最近一次成功刷新的结果计算。",
                    needsAttention: false))
            }
        } else {
            rows.append(RetentionCheckRow(
                title: "数据刷新",
                statusText: "尚未刷新",
                detail: "还没有成功读取过健康记录，覆盖一览暂时没有依据；授权并重新读取后这里会更新。",
                needsAttention: true))
        }

        let attentionCount = rows.filter { $0.needsAttention }.count
        let summaryText: String
        if attentionCount == 0 {
            summaryText = "自检完成：暂无需要处理项。你的日志与档案不会被自动删除，只有临时文件可一键清理。"
        } else {
            summaryText = "自检完成：\(attentionCount) 项建议看一下（见下方标记）。自检只提示，不会替你删除任何数据。"
        }
        return RetentionSelfCheck(rows: rows,
                                  attentionCount: attentionCount,
                                  summaryText: summaryText)
    }

    /// 字节数的人读文本（KB/MB/GB，一位小数，去掉无意义的 .0）。
    public static func sizeText(_ bytes: Int64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let units = ["KB", "MB", "GB"]
        var value = Double(bytes)
        var unitIndex = -1
        while value >= 1024 && unitIndex < units.count - 1 {
            value /= 1024
            unitIndex += 1
        }
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() {
            return "\(Int(rounded)) \(units[unitIndex])"
        }
        return String(format: "%.1f %@", rounded, units[unitIndex])
    }
}
