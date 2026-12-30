import Foundation

// Build 272 线A：心电四十期（分类近175天对照、测量近175天对照）。
// 口径：近175个完整日与紧挨着的此前175个完整日滚动对照，
// 今天不进窗口；与周历（自然周、周一起始+本周至今）、
// 十五期近30天对照、十六期近7天对照、十七期近14天对照、
// 十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、
// 二十二期近49天对照、二十三期近56天对照、
// 二十四期近63天对照、
// 二十五期近70天对照、
// 二十六期近77天对照、
// 二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照明确区分，不按自然周切分，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天与近168天。
// 心电只读近 90 个完整日，90 天读窗覆盖不了 350 天对照窗：
// 此前175天最前面 260 天可能读不到，此前段条数与占比可能低估，
// 文案明示；350 天窗口之前、
// 今天与未来记录单列计数排除。
// 每段 175 天约二十五周，比 168 天窗通常记录更多、稍稳一些，
// 比 30 天窗记录更多但更不贴近最近；占比仍可能被连续二十二二十三周的测量左右，
// 只看个大概，文案明示。
// 分类是苹果系统对单次测量的标注，这里只计数、不解释
// 含义、不作诊断；两段差只描述记录构成与测量习惯，不
// 证明身体变化。任一段无测量明说不能对照，不填零占比、
// 不冒充正常，没测不等于心脏正常。

/// 两段滚动窗口的共同计算：近175天与此前175天。
private enum ECGRolling175Window {
    /// recent 为 [today-175天, today)，prior 为
    /// [today-350天, today-175天)，今天不进窗口。
    static func bounds(now: Date, calendar: Calendar)
        -> (priorStart: Date, recentStart: Date, today: Date) {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(
            byAdding: .day, value: -175, to: today) ?? today
        let priorStart = calendar.date(
            byAdding: .day, value: -350, to: today) ?? today
        return (priorStart, recentStart, today)
    }

    static func segments(records: [ECGSummary], now: Date,
                         calendar: Calendar)
        -> (recent: [ECGSummary], prior: [ECGSummary]) {
        let bounds = bounds(now: now, calendar: calendar)
        return (
            recent: records.filter {
                $0.recordedAt >= bounds.recentStart
                    && $0.recordedAt < bounds.today
            },
            prior: records.filter {
                $0.recordedAt >= bounds.priorStart
                    && $0.recordedAt < bounds.recentStart
            })
    }

    static func sharePercent(count: Int, total: Int) -> Int? {
        guard total > 0 else { return nil }
        return Int((Double(count) / Double(total) * 100).rounded())
    }

    /// 窗口之前、今天与未来记录的附注；三者都为零时为空串。
    static func excludedNote(beforeWindowCount: Int, todayExcluded: Int,
                             futureExcluded: Int) -> String {
        var text = ""
        if beforeWindowCount > 0 {
            text += "另有 \(beforeWindowCount) 条在 350 天窗口之前，未计入对照。"
        }
        if todayExcluded > 0 {
            text += "今天的 \(todayExcluded) 条还没过完完整日，未计入对照。"
        }
        if futureExcluded > 0 {
            text += "有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    static func excludedCounts(records: [ECGSummary], now: Date,
                               calendar: Calendar)
        -> (before: Int, today: Int, future: Int) {
        let bounds = bounds(now: now, calendar: calendar)
        return (
            before: records.filter {
                $0.recordedAt < bounds.priorStart
            }.count,
            today: records.filter {
                $0.recordedAt >= bounds.today && $0.recordedAt <= now
            }.count,
            future: records.filter { $0.recordedAt > now }.count)
    }

    /// 两段占比相差的描述：用未四舍五入占比相减，渲染
    /// 一位小数个百分点，只描述不判哪段更好。
    static func diffText(metric: String, recentFraction: Double,
                         priorFraction: Double) -> String {
        let diff = (recentFraction - priorFraction) * 100
        let rendered = String(format: "%.1f", abs(diff))
        if rendered == "0.0" {
            return "两段\(metric)相同，相差 0.0 个百分点"
        }
        let direction = diff > 0 ? "高" : "低"
        return "近175天\(metric)比此前175天\(direction) \(rendered) 个百分点"
    }
}

/// 分类近175天对照：两段条数、出现几类、分类构成与最多
/// 的一类占该段比例。只看记录构成，不解释分类含义。
public struct ECGClassificationRolling175: Sendable {
    public struct Entry: Equatable, Sendable, Identifiable {
        public let classification: String
        public let count: Int
        /// 占该段条数百分比（四舍五入）。
        public let sharePercent: Int
        public var id: String { classification }
    }

    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        /// 条数降序、并列按名称升序的分类构成。
        public let composition: [Entry]
        public var id: String { label }

        public var classificationCount: Int { composition.count }
        public var topClassification: String? {
            composition.first?.classification
        }
        public var topCount: Int { composition.first?.count ?? 0 }

        /// 最多的一类占该段条数比例（未四舍五入）；无记录为 nil。
        public var topShareFraction: Double? {
            guard count > 0 else { return nil }
            return Double(topCount) / Double(count)
        }

        /// 最多的一类占该段条数百分比（四舍五入）；无记录为 nil。
        public var topSharePercent: Int? {
            ECGRolling175Window.sharePercent(count: topCount, total: count)
        }

        public var lineText: String {
            guard count > 0, let topClassification,
                  let topSharePercent else {
                return "\(label)：没有记录"
            }
            let detail = composition.map {
                "\($0.classification) \($0.count) 条（\($0.sharePercent)%）"
            }.joined(separator: "、")
            return "\(label)：\(count) 条 · \(classificationCount) 类"
                + " · 最多的是\(topClassification) \(topCount) 条"
                + "，约占该段 \(topSharePercent)% · \(detail)"
        }
    }

    /// 近175天在前、此前175天在后。
    public let segments: [Segment]
    public let totalCount: Int
    public let beforeWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGRolling175Window.excludedNote(
            beforeWindowCount: beforeWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近350个完整日没有心电记录，分类近175天对照无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let recent = segments[0]
        let prior = segments[1]
        var text = "近350个完整日共 \(totalCount) 条"
            + "（近175天 \(recent.count) 条、此前175天 \(prior.count) 条）。"
            + "滚动窗口对照，不按自然周切分；"
            + "每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，"
            + "占比仍可能被连续二十二二十三周的测量左右，只看个大概；"
            + "心电只读近 90 个完整日，覆盖不了 350 天对照窗，"
            + "此前175天最前面 260 天可能读不到，此前段可能低估；"
        if let recentFraction = recent.topShareFraction,
           let priorFraction = prior.topShareFraction {
            text += ECGRolling175Window.diffText(
                metric: "最多的一类占该段比例",
                recentFraction: recentFraction,
                priorFraction: priorFraction)
                + "，只描述记录构成。"
            if recent.count != prior.count {
                text += "两段条数不同，记录少的一段占比易被单次测量左右。"
            }
        } else {
            let empty = recent.count == 0 ? "近175天" : "此前175天"
            text += "\(empty)没有记录，两段不能对照，不填零占比；"
                + "没测不等于心脏正常。"
        }
        text += "分类是苹果系统对单次测量的标注，这里只计数、"
            + "不解释含义、不作诊断；两段差只提示记录构成"
            + "与测量习惯，不证明身体变化；"
            + "某类某段没出现不代表心脏正常。"
        return text + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGClassificationRolling175 {
        let split = ECGRolling175Window.segments(
            records: records, now: now, calendar: calendar)
        func segment(label: String,
                     segmentRecords: [ECGSummary]) -> Segment {
            var counts: [String: Int] = [:]
            for record in segmentRecords {
                counts[record.classification, default: 0] += 1
            }
            // 构成：条数降序，并列按名称升序，保证结果稳定。
            let composition = counts.sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }.map { name, amount in
                Entry(classification: name, count: amount,
                      sharePercent: ECGRolling175Window.sharePercent(
                          count: amount, total: segmentRecords.count) ?? 0)
            }
            return Segment(label: label, count: segmentRecords.count,
                           composition: composition)
        }
        let excluded = ECGRolling175Window.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGClassificationRolling175(
            segments: [segment(label: "近175天", segmentRecords: split.recent),
                       segment(label: "此前175天", segmentRecords: split.prior)],
            totalCount: split.recent.count + split.prior.count,
            beforeWindowCount: excluded.before,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}

/// 测量近175天对照：两段测量次数与有测天数（分母各 175 天）。
/// 只描述测量习惯，不评价该不该测。
public struct ECGMeasurementRolling175: Sendable {
    public struct Segment: Equatable, Sendable, Identifiable {
        public let label: String
        public let count: Int
        public let measuredDays: Int
        public var id: String { label }

        /// 有测天数占该段 175 天比例（未四舍五入）；无记录为 nil。
        public var measuredShareFraction: Double? {
            guard count > 0 else { return nil }
            return Double(measuredDays) / 175
        }

        /// 有测天数占该段 175 天百分比（四舍五入）；无记录为 nil。
        public var measuredSharePercent: Int? {
            guard count > 0 else { return nil }
            return ECGRolling175Window.sharePercent(
                count: measuredDays, total: 175)
        }

        public var lineText: String {
            guard count > 0, let measuredSharePercent else {
                return "\(label)：没有记录"
            }
            return "\(label)：\(count) 条（\(measuredDays) 天）"
                + " · 175 天里有测 \(measuredDays) 天"
                + "，约占 \(measuredSharePercent)%"
        }
    }

    /// 近175天在前、此前175天在后。
    public let segments: [Segment]
    public let totalCount: Int
    public let beforeWindowCount: Int
    public let todayExcluded: Int
    public let futureExcluded: Int

    public var summaryLine: String {
        let note = ECGRolling175Window.excludedNote(
            beforeWindowCount: beforeWindowCount,
            todayExcluded: todayExcluded, futureExcluded: futureExcluded)
        guard totalCount > 0 else {
            return "近350个完整日没有心电记录，测量近175天对照无从统计。"
                + "没有记录不代表心脏正常，只是没测或没同步。" + note
        }
        let recent = segments[0]
        let prior = segments[1]
        var text = "近350个完整日共 \(totalCount) 条"
            + "（近175天 \(recent.count) 条、此前175天 \(prior.count) 条）。"
            + "滚动窗口对照，不按自然周切分；"
            + "每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，"
            + "占比仍可能被连续二十二二十三周的测量左右，只看个大概；"
            + "心电只读近 90 个完整日，覆盖不了 350 天对照窗，"
            + "此前175天最前面 260 天可能读不到，此前段可能低估；"
        if let recentFraction = recent.measuredShareFraction,
           let priorFraction = prior.measuredShareFraction {
            text += ECGRolling175Window.diffText(
                metric: "有测天数占该段天数比例",
                recentFraction: recentFraction,
                priorFraction: priorFraction)
                + "，只描述测量习惯。"
            if recent.count != prior.count {
                text += "两段条数不同，记录少的一段占比易被单次测量左右。"
            }
        } else {
            let empty = recent.count == 0 ? "近175天" : "此前175天"
            text += "\(empty)没有记录，两段不能对照，不填零占比；"
                + "没测不等于心脏正常。"
        }
        text += "两段只描述测量习惯，不证明身体变化，"
            + "也不评价该不该测；某段没测只说明没测，不代表心脏正常。"
            + "有不适请及时就医，不要等对照窗口。"
        return text + note
    }

    public static func summarize(records: [ECGSummary],
                                 now: Date = Date(),
                                 calendar: Calendar = .current
    ) -> ECGMeasurementRolling175 {
        let split = ECGRolling175Window.segments(
            records: records, now: now, calendar: calendar)
        func segment(label: String,
                     segmentRecords: [ECGSummary]) -> Segment {
            Segment(label: label, count: segmentRecords.count,
                    measuredDays: Set(segmentRecords.map {
                        calendar.startOfDay(for: $0.recordedAt)
                    }).count)
        }
        let excluded = ECGRolling175Window.excludedCounts(
            records: records, now: now, calendar: calendar)
        return ECGMeasurementRolling175(
            segments: [segment(label: "近175天", segmentRecords: split.recent),
                       segment(label: "此前175天", segmentRecords: split.prior)],
            totalCount: split.recent.count + split.prior.count,
            beforeWindowCount: excluded.before,
            todayExcluded: excluded.today,
            futureExcluded: excluded.future)
    }
}
