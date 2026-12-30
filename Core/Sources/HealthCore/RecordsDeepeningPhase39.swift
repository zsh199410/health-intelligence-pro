import Foundation

/// Build 268 线A：记录页三十九期纯逻辑。
/// 症状近168天对照 / 日志近168天对照。
/// 口径：近 168 个完整日与紧挨着的此前 168 个完整日滚动
/// 对照，今天不进窗口，边界随日期滚动。与周历（自然周、
/// 周一起始加本周至今）、十五期近30天对照、十六期近7天
/// 对照、十七期近14天对照、十八期近21天对照、十九期
/// 近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照不同：这里不按自然周切，
/// 两段各 168 天约二十四周，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天与近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天。日志
/// 时间戳是用户记下的记录时刻，真实时刻零点按所在日期
/// 归段，不一定是症状开始的时刻；对照只描述记录分布
/// 与记录习惯。每段 168 天约二十四周，比 161 天窗稍稳、
/// 比 30 天窗记录更多但更不贴近最近，有记占比仍可能被
/// 连续二十一二十二周的记录左右，只看个大概。没记不等于没有症状，症状部分
/// 只数记录、不表示严重程度、不作诊断；日志部分只看
/// 记录习惯，久没记录不代表相关问题消失。任一段无记录
/// 明说不能对照、不填零占比、不报相差；窗口外/今天/
/// 未来单列。
public enum RecordsDeepeningPhase39 {

    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        /// 有记录的天数（同日多条只算一天）。
        public let recordedDays: Int
        /// 有记天数占该段 168 天百分比（四舍五入）；
        /// 该段无记录为 nil，不填零。
        public let recordedSharePercent: Int?
        public var id: String { label }

        public var lineText: String {
            guard count > 0, let recordedSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条（\(recordedDays) 天）"
                + " · 有记 \(recordedDays)/168 天"
                + "（\(recordedSharePercent)%）"
        }
    }

    public struct Rolling: Equatable, Sendable {
        /// 近168天、此前168天固定序。
        public let segments: [Segment]
        public let totalCount: Int
        public let outsideWindowCount: Int
        public let todayExcluded: Int
        public let futureExcluded: Int
        public let summaryLine: String
    }

    private static let labels = ["近168天", "此前168天"]

    /// 症状近168天对照：只数类别为「症状」的日志。
    public static func symptomRolling168(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> Rolling {
        rolling(
            entries: entries.filter { $0.category == .symptom }, now: now,
            calendar: calendar, noun: "症状记录",
            emptyText: "近 336 个完整日没有症状记录，症状近168天对照无从统计。"
                + "没记不等于没有症状，只是没记下来。",
            footer: "日志时间是记下的时刻，不一定是症状开始的时刻；"
                + "对照只看记录分布，不表示严重程度、不作诊断，"
                + "某段没记不代表那段没有症状。"
                + "每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，有记占比仍可能被连续二十一二十二周的记录左右，只看个大概。"
                + "症状持续或加重请及时就医，不要等对照。")
    }

    /// 日志近168天对照：全部类别日志。
    public static func journalRolling168(
        entries: [JournalEntry], now: Date,
        calendar: Calendar = .current) -> Rolling {
        rolling(
            entries: entries, now: now, calendar: calendar, noun: "日志",
            emptyText: "近 336 个完整日没有日志，日志近168天对照无从统计。"
                + "久没记录不代表相关问题消失，只是没记下来。",
            footer: "对照只看记录习惯，不证明身体变化；"
                + "某段没记只说明没在那段记，"
                + "久没记录不代表相关问题消失。"
                + "每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，有记占比仍可能被连续二十一二十二周的记录左右，只看个大概。")
    }

    private static func rolling(
        entries: [JournalEntry], now: Date, calendar: Calendar,
        noun: String, emptyText: String,
        footer: String) -> Rolling {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day, value: -168, to: today)
            ?? today
        let priorStart = calendar.date(byAdding: .day, value: -336, to: today)
            ?? today
        let recent = entries.filter {
            $0.timestamp >= recentStart && $0.timestamp < today
        }
        let prior = entries.filter {
            $0.timestamp >= priorStart && $0.timestamp < recentStart
        }
        let outsideWindowCount = entries.filter {
            $0.timestamp < priorStart
        }.count
        let todayExcluded = entries.filter {
            $0.timestamp >= today && $0.timestamp <= now
        }.count
        let futureExcluded = entries.filter { $0.timestamp > now }.count

        let segments = [recent, prior].enumerated().map { index, segmentEntries in
            let recordedDays = Set(segmentEntries.map {
                calendar.startOfDay(for: $0.timestamp)
            }).count
            return Segment(
                label: labels[index],
                count: segmentEntries.count,
                recordedDays: recordedDays,
                recordedSharePercent: segmentEntries.isEmpty ? nil
                    : Int((Double(recordedDays) / 168 * 100).rounded()))
        }
        let totalCount = recent.count + prior.count

        var note = ""
        if outsideWindowCount > 0 {
            note += "另有 \(outsideWindowCount) 条在近 336 个完整日窗口之外，未计入对照。"
        }
        if todayExcluded > 0 {
            note += "今天的 \(todayExcluded) 条还没过完完整日，未计入对照。"
        }
        if futureExcluded > 0 {
            note += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }

        let summary: String
        if totalCount == 0 {
            summary = emptyText + note
        } else {
            var parts = ["近168天与此前168天共 \(totalCount) 条\(noun)"
                + "（近168个完整日与紧挨着的此前168个完整日对照，"
                + "今天不进窗口；这是滚动窗口，和按自然周分的周历、"
                + "十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天与近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天）"]
            if recent.isEmpty || prior.isEmpty {
                let missing = recent.isEmpty ? labels[0] : labels[1]
                parts.append("\(missing)没有记录，两段不能对照，不报相差")
            } else {
                parts.append(spreadLine(recentDays: segments[0].recordedDays,
                                        priorDays: segments[1].recordedDays))
            }
            summary = parts.joined(separator: " · ") + "。" + footer + note
        }

        return Rolling(
            segments: segments, totalCount: totalCount,
            outsideWindowCount: outsideWindowCount,
            todayExcluded: todayExcluded,
            futureExcluded: futureExcluded,
            summaryLine: summary)
    }

    /// 两段有记占比相差描述：用未四舍五入的有记天数占比
    /// 相减，渲染一位小数个百分点，带方向只描述记录分布，
    /// 不判哪段更好。
    private static func spreadLine(recentDays: Int, priorDays: Int) -> String {
        let diff = Double(recentDays - priorDays) / 168 * 100
        let rendered = String(format: "%.1f", abs(diff))
        if recentDays == priorDays {
            return "两段有记占比相同，相差 \(rendered) 个百分点，只描述记录分布"
        }
        let direction = diff > 0 ? "高" : "低"
        return "有记占比近168天比此前168天\(direction) \(rendered) 个百分点，只描述记录分布"
    }
}
