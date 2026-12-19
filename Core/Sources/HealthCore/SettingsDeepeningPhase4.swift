import Foundation

/// Build 94 线B：设置页四期纯逻辑。
/// 备份新鲜度趋势 / 授权覆盖趋势。
/// 口径：备份新鲜度只统计本机 PDF 报告导出记录（导出历史只记时间），
/// 生成过文件不等于已分享、已保存到别处，更不等于完整备份；
/// 授权覆盖只按各指标最近一条记录的年龄分档陈述，
/// 「暂无记录」可能是未授权也可能是手表未产生数据，
/// HealthKit 不允许 App 区分，所以这不是授权开关清单；
/// 没有记录不等于测量正常，读取失败与无记录严格分开。
public enum SettingsDeepeningPhase4 {

    // MARK: - 备份新鲜度趋势（本机报告导出记录）

    public struct BackupFreshnessTrend: Equatable, Sendable {
        /// 纳入统计的导出次数（未来时间戳不计）。
        public let totalCount: Int
        /// 距上次导出整天数；从未导出为 nil。
        public let daysSinceLastExport: Int?
        /// 近 30 天（含今天）导出次数。
        public let last30DaysCount: Int
        /// 此前 30 天（31–60 天前）导出次数。
        public let prior30DaysCount: Int
        /// 相邻两次导出间隔天数的中位数；少于 3 次为 nil，不硬凑节奏。
        public let medianIntervalDays: Double?
        /// 最长一次导出间隔天数；少于 2 次为 nil。
        public let longestGapDays: Int?
        /// 未来时间戳被排除的记录条数。
        public let futureExcluded: Int
        /// 从未导出或超过 30 天没导出时建议看一下；只是提示。
        public let needsAttention: Bool
        public let detailLine: String
    }

    /// 超过这个天数没导出才提示（30 天）。
    public static let backupStaleDays = 30

    /// 按本机导出历史看备份新鲜度与节奏：
    /// 最近一次距今、近 30 天与此前 30 天次数对照、间隔中位数与最长间隔。
    /// 只陈述本机记录，不判断文件是否还在、是否已分享保存。
    public static func backupFreshnessTrend(
        exportDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> BackupFreshnessTrend {
        let valid = exportDates.filter { $0 <= now }.sorted()
        let futureExcluded = exportDates.count - valid.count
        let today = calendar.startOfDay(for: now)

        func ageDays(of date: Date) -> Int {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: date),
                to: today).day ?? 0)
        }

        guard let last = valid.last else {
            return BackupFreshnessTrend(
                totalCount: 0,
                daysSinceLastExport: nil,
                last30DaysCount: 0,
                prior30DaysCount: 0,
                medianIntervalDays: nil,
                longestGapDays: nil,
                futureExcluded: futureExcluded,
                needsAttention: true,
                detailLine: "本机还没有 PDF 报告导出记录。导出一次后这里会显示新鲜度与节奏；导出只生成文件，不等于已分享或已保存到别处，也不等于完整备份。")
        }

        let daysSinceLast = ageDays(of: last)
        let ages = valid.map(ageDays)
        let last30 = ages.filter { $0 < 30 }.count
        let prior30 = ages.filter { $0 >= 30 && $0 < 60 }.count

        var intervals: [Int] = []
        if valid.count >= 2 {
            for index in 1..<valid.count {
                intervals.append(max(0, calendar.dateComponents(
                    [.day],
                    from: calendar.startOfDay(for: valid[index - 1]),
                    to: calendar.startOfDay(for: valid[index])).day ?? 0))
            }
        }
        let medianInterval: Double? = valid.count >= 3
            ? median(intervals.map(Double.init)) : nil
        let longestGap = intervals.max()
        let stale = daysSinceLast > backupStaleDays

        let when = daysSinceLast == 0 ? "今天" : "\(daysSinceLast) 天前"
        var detail = "本机共导出 \(valid.count) 次，上次在\(when)；近 30 天 \(last30) 次，此前 30 天 \(prior30) 次。"
        if let medianInterval {
            detail += "相邻两次导出间隔中位数约 \(numberText(medianInterval)) 天"
            if let longestGap {
                detail += "，最长间隔 \(longestGap) 天"
            }
            detail += "。"
        } else if valid.count == 2, let longestGap {
            detail += "两次导出间隔 \(longestGap) 天，次数还少，看不出固定节奏。"
        } else {
            detail += "只有 1 次记录，看不出固定节奏。"
        }
        if stale {
            detail += "已超过 \(backupStaleDays) 天没导出，想留一份最新报告时可在报告页导出。"
        }
        detail += "这里只统计本机导出记录，生成过文件不说明已分享或已保存到别处，也不等于完整备份。"

        return BackupFreshnessTrend(
            totalCount: valid.count,
            daysSinceLastExport: daysSinceLast,
            last30DaysCount: last30,
            prior30DaysCount: prior30,
            medianIntervalDays: medianInterval,
            longestGapDays: longestGap,
            futureExcluded: futureExcluded,
            needsAttention: stale,
            detailLine: detail)
    }

    // MARK: - 授权覆盖趋势（指标记录新鲜度分档）

    public struct AuthorizationCoverageTrend: Equatable, Sendable {
        public let totalCount: Int
        /// 最近记录在 1 天内（含今天）的指标数。
        public let within1DayCount: Int
        /// 最近记录在 2–7 天前的指标数。
        public let within7DaysCount: Int
        /// 最近记录在 8–30 天前的指标数。
        public let within30DaysCount: Int
        /// 最近记录超过 30 天前的指标数。
        public let staleOver30DaysCount: Int
        /// 暂无记录的指标数（未授权与未产生数据不可区分）。
        public let noRecordCount: Int
        /// 本轮读取失败的指标数，与无记录分开。
        public let readFailedCount: Int
        /// 有记录指标最近记录年龄（天）的中位数；无记录为 nil。
        public let medianRecordAgeDays: Double?
        /// 距上次成功刷新整天数；尚未刷新为 nil。
        public let daysSinceRefresh: Int?
        /// 有读取失败、尚未刷新或刷新超过 7 天时建议看一下；只是提示。
        public let needsAttention: Bool
        public let detailLine: String
    }

    /// 超过这个天数没成功刷新才提示（7 天，与保留自检同口径）。
    public static let refreshStaleDays = 7

    /// 把覆盖一览按记录年龄分档，看覆盖是新鲜、变旧还是缺失：
    /// 1 天内 / 2–7 天 / 8–30 天 / 超 30 天 / 暂无 / 读取失败。
    /// 分档只陈述记录新鲜度，不判断授权开关状态，也不判正常异常。
    public static func authorizationCoverageTrend(
        coverage: MetricCoverageSummary,
        lastRefreshedAt: Date?,
        now: Date,
        calendar: Calendar = .current
    ) -> AuthorizationCoverageTrend {
        let today = calendar.startOfDay(for: now)
        var within1 = 0, within7 = 0, within30 = 0, stale = 0
        var ages: [Double] = []
        for entry in coverage.entries {
            switch entry.status {
            case .readFailed, .noRecord:
                continue
            case .recorded:
                guard let recordedAt = entry.recordedAt else { continue }
                let age = max(0, calendar.dateComponents(
                    [.day], from: calendar.startOfDay(for: recordedAt),
                    to: today).day ?? 0)
                ages.append(Double(age))
                if age <= 1 {
                    within1 += 1
                } else if age <= 7 {
                    within7 += 1
                } else if age <= 30 {
                    within30 += 1
                } else {
                    stale += 1
                }
            }
        }
        let medianAge = ages.isEmpty ? nil : median(ages)
        let daysSinceRefresh = lastRefreshedAt.map {
            max(0, calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: $0),
                to: today).day ?? 0)
        }
        let refreshStale = daysSinceRefresh.map { $0 > refreshStaleDays } ?? true
        let needsAttention = coverage.readFailedCount > 0 || refreshStale

        var detail: String
        if coverage.totalCount == 0 {
            detail = "指标目录为空，暂时没有可统计的覆盖情况。"
        } else {
            detail = "\(coverage.totalCount) 项指标：\(within1) 项最近记录在 1 天内，\(within7) 项在 2–7 天前，\(within30) 项在 8–30 天前，\(stale) 项超过 30 天前"
            if coverage.noRecordCount > 0 {
                detail += "，\(coverage.noRecordCount) 项暂无记录"
            }
            if coverage.readFailedCount > 0 {
                detail += "，\(coverage.readFailedCount) 项本轮读取失败"
            }
            detail += "。"
            if let medianAge {
                detail += "有记录指标的最近记录年龄中位数约 \(numberText(medianAge)) 天。"
            }
        }
        if let daysSinceRefresh {
            if daysSinceRefresh > refreshStaleDays {
                detail += "已 \(daysSinceRefresh) 天没有成功刷新，分档可能不是最新状态，可在上方重新读取健康记录。"
            }
        } else {
            detail += "还没有成功刷新过，分档暂时没有依据；授权并重新读取后这里会更新。"
        }
        detail += "「暂无记录」可能是未授权读取，也可能是手表未产生该项数据，系统不允许 App 区分，所以这里不是授权开关清单；没有记录不等于测量正常。"

        return AuthorizationCoverageTrend(
            totalCount: coverage.totalCount,
            within1DayCount: within1,
            within7DaysCount: within7,
            within30DaysCount: within30,
            staleOver30DaysCount: stale,
            noRecordCount: coverage.noRecordCount,
            readFailedCount: coverage.readFailedCount,
            medianRecordAgeDays: medianAge,
            daysSinceRefresh: daysSinceRefresh,
            needsAttention: needsAttention,
            detailLine: detail)
    }

    // MARK: - 工具

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 1 { return sorted[middle] }
        return (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// 整数不带小数点，非整数保留一位小数。
    private static func numberText(_ value: Double) -> String {
        if value == value.rounded() { return "\(Int(value))" }
        return String(format: "%.1f", value)
    }
}
