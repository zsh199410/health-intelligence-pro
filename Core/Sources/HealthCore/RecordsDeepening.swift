import Foundation

/// Build 78 线A：记录页深化纯逻辑。
/// 日志月统计 / 标签趋势 / 记录完整度。
/// 口径：只统计用户自己记下的日志与指标新鲜度，不作健康判断；
/// 没记录不等于没发生、更不等于正常；未来时间戳的日志不进统计并明示。
/// 日志没有独立标签字段，标签从标题/详情里的「#标签」解析。
public enum RecordsDeepening {

    // MARK: - 日志月统计

    public struct MonthStats: Equatable, Sendable {
        /// 本月（截至今天）日志条数。
        public let currentMonthCount: Int
        /// 上月整月日志条数。
        public let previousMonthCount: Int
        /// 本月有记录的天数。
        public let recordedDays: Int
        /// 本月已过去的天数（含今天），作分母。
        public let elapsedDays: Int
        /// 本月各类别条数（按类别固定顺序，零也保留）。
        public let categoryCounts: [(category: JournalEntry.Category, count: Int)]
        /// 未来时间戳被排除的条数。
        public let futureExcluded: Int
        public let detailLine: String

        public static func == (lhs: MonthStats, rhs: MonthStats) -> Bool {
            lhs.currentMonthCount == rhs.currentMonthCount
                && lhs.previousMonthCount == rhs.previousMonthCount
                && lhs.recordedDays == rhs.recordedDays
                && lhs.elapsedDays == rhs.elapsedDays
                && lhs.futureExcluded == rhs.futureExcluded
                && lhs.detailLine == rhs.detailLine
                && lhs.categoryCounts.count == rhs.categoryCounts.count
                && zip(lhs.categoryCounts, rhs.categoryCounts).allSatisfy {
                    $0.category == $1.category && $0.count == $1.count
                }
        }
    }

    public static func monthStats(entries: [JournalEntry], now: Date,
                                  calendar: Calendar = .current) -> MonthStats {
        let valid = entries.filter { $0.timestamp <= now }
        let futureExcluded = entries.count - valid.count
        let current = valid.filter {
            calendar.isDate($0.timestamp, equalTo: now, toGranularity: .month)
        }
        let previousMonthDate = calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let previous = valid.filter {
            calendar.isDate($0.timestamp, equalTo: previousMonthDate, toGranularity: .month)
        }
        let recordedDays = Set(current.map { calendar.startOfDay(for: $0.timestamp) }).count
        let elapsedDays = calendar.component(.day, from: now)
        let categoryCounts = JournalEntry.Category.allCases.map { category in
            (category: category, count: current.filter { $0.category == category }.count)
        }
        let detail: String
        if current.isEmpty && previous.isEmpty {
            detail = "本月和上月都还没有日志；没记录不等于没发生"
        } else {
            let delta = current.count - previous.count
            let deltaText = delta == 0 ? "与上月整月持平"
                : (delta > 0 ? "比上月整月多 \(delta) 条" : "比上月整月少 \(-delta) 条")
            detail = "本月已记 \(current.count) 条（\(recordedDays)/\(elapsedDays) 天有记录），\(deltaText)；上月整月 \(previous.count) 条"
        }
        return MonthStats(currentMonthCount: current.count,
                          previousMonthCount: previous.count,
                          recordedDays: recordedDays,
                          elapsedDays: elapsedDays,
                          categoryCounts: categoryCounts,
                          futureExcluded: futureExcluded,
                          detailLine: detail)
    }

    // MARK: - 标签趋势

    /// 从文本解析「#标签」：# 后连续非空白、非标点的字串，去重保序。
    public static func hashtags(in text: String) -> [String] {
        var result: [String] = []
        var current: String?
        func flush() {
            if let tag = current, !tag.isEmpty, !result.contains(tag) {
                result.append(tag)
            }
            current = nil
        }
        for character in text {
            if character == "#" {
                flush()
                current = ""
            } else if current != nil {
                if character.isWhitespace || character.isPunctuation {
                    flush()
                } else {
                    current?.append(character)
                }
            }
        }
        flush()
        return result
    }

    public struct TagTrend: Equatable, Sendable {
        public let tag: String
        /// 近 30 天出现次数（按条计，一条多次只算一次）。
        public let recentCount: Int
        /// 此前 30 天出现次数。
        public let priorCount: Int
        public let detailLine: String
    }

    /// 近 30 天 vs 此前 30 天的标签出现趋势，按近 30 天次数降序取前 limit 个。
    /// 两窗都为零的标签不出现；没有标签时返回空数组，由页面明示用法。
    public static func tagTrends(entries: [JournalEntry], now: Date,
                                 limit: Int = 5) -> [TagTrend] {
        let day: TimeInterval = 24 * 3600
        var recent: [String: Int] = [:]
        var prior: [String: Int] = [:]
        for entry in entries where entry.timestamp <= now {
            let age = now.timeIntervalSince(entry.timestamp)
            let tags = hashtags(in: entry.title + " " + entry.detail)
            if age < 30 * day {
                for tag in tags { recent[tag, default: 0] += 1 }
            } else if age < 60 * day {
                for tag in tags { prior[tag, default: 0] += 1 }
            }
        }
        let allTags = Set(recent.keys).union(prior.keys)
        let trends = allTags.map { tag -> TagTrend in
            let recentCount = recent[tag] ?? 0
            let priorCount = prior[tag] ?? 0
            let detail: String
            if priorCount == 0 {
                detail = "#\(tag) 近 30 天 \(recentCount) 次，此前 30 天没有"
            } else if recentCount == 0 {
                detail = "#\(tag) 近 30 天没有，此前 30 天 \(priorCount) 次"
            } else if recentCount == priorCount {
                detail = "#\(tag) 近 30 天 \(recentCount) 次，与此前持平"
            } else {
                detail = "#\(tag) 近 30 天 \(recentCount) 次，此前 \(priorCount) 次"
            }
            return TagTrend(tag: tag, recentCount: recentCount,
                            priorCount: priorCount, detailLine: detail)
        }
        return Array(trends.sorted {
            if $0.recentCount != $1.recentCount { return $0.recentCount > $1.recentCount }
            if $0.priorCount != $1.priorCount { return $0.priorCount > $1.priorCount }
            return $0.tag < $1.tag
        }.prefix(max(limit, 0)))
    }

    // MARK: - 记录完整度

    public struct Completeness: Equatable, Sendable {
        public let metricTotal: Int
        public let metricRecent: Int
        public let metricStale: Int
        public let metricMissing: Int
        public let journalTotal: Int
        /// 写了详情（非空）的日志条数。
        public let journalWithDetail: Int
        public let detailLine: String
    }

    /// 完整度只数「有没有、新不新」，不打健康分：
    /// 指标按 RecordFreshness 三分，日志数详情填写情况。
    public static func completeness(metricRecordedAts: [Date?],
                                    entries: [JournalEntry],
                                    now: Date) -> Completeness {
        var recent = 0, stale = 0, missing = 0
        for recordedAt in metricRecordedAts {
            switch RecordFreshness.classify(recordedAt: recordedAt, now: now) {
            case .recent: recent += 1
            case .stale: stale += 1
            case .missing: missing += 1
            }
        }
        let withDetail = entries.filter {
            !$0.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        let metricPart = metricRecordedAts.isEmpty
            ? "暂无指标目录"
            : "指标 \(metricRecordedAts.count) 项：近 7 天有记录 \(recent) 项、超过 7 天未更新 \(stale) 项、暂无记录 \(missing) 项"
        let journalPart = entries.isEmpty
            ? "日志暂无"
            : "日志 \(entries.count) 条，其中 \(withDetail) 条写了详情"
        return Completeness(metricTotal: metricRecordedAts.count,
                            metricRecent: recent,
                            metricStale: stale,
                            metricMissing: missing,
                            journalTotal: entries.count,
                            journalWithDetail: withDetail,
                            detailLine: metricPart + "；" + journalPart + "。暂无或陈旧不等于正常")
    }
}
