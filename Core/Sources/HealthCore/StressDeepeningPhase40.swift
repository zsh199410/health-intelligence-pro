import Foundation

/// Build 271 线A：压力页深化四十期（分布近175天对照 +
/// 恢复近175天对照）。窗口为近 175 个完整日与紧挨着的
/// 此前 175 个完整日两段滚动对照，今天还没过完不进
/// 窗口；边界随日期滚动，不按自然周切分。与十五期
/// 近30天对照（近 30 个完整日与此前 30 个完整日）、
/// 十六期近7天对照（近 7 个完整日与此前 7 个完整日）、
/// 十七期近14天对照（近 14 个完整日与此前 14 个完整日）、
/// 十八期近21天对照（近 21 个完整日与此前 21 个完整日）、
/// 十九期近28天对照（近 28 个完整日与此前 28 个完整日）、
/// 二十期近35天对照（近 35 个完整日与此前 35 个完整日）、
/// 二十一期近42天对照（近 42 个完整日与此前 42 个完整日）、
/// 二十二期近49天对照（近 49 个完整日与此前 49 个完整日）、
/// 二十三期近56天对照（近 56 个完整日与此前 56 个完整日）、
/// 二十四期近63天对照（近 63 个完整日与此前 63 个完整日）、
/// 二十五期近70天对照（近 70 个完整日与此前 70 个完整日）、
/// 二十六期近77天对照（近 77 个完整日与此前 77 个完整日）、
/// 二十七期近84天对照（近 84 个完整日与此前 84 个完整日）、
/// 二十八期近91天对照（近 91 个完整日与此前 91 个完整日）、
/// 二十九期近98天对照（近 98 个完整日与此前 98 个完整日）、
/// 三十期近105天对照（近 105 个完整日与此前 105 个完整日）、
/// 三十一期近112天对照（近 112 个完整日与此前 112 个完整日）、
/// 三十二期近119天对照（近 119 个完整日与此前 119 个完整日）、
/// 三十三期近126天对照（近 126 个完整日与此前 126 个完整日）、
/// 三十四期近133天对照（近 133 个完整日与此前 133 个完整日）、
/// 三十五期近140天对照（近 140 个完整日与此前 140 个完整日）、
/// 三十六期近147天对照（近 147 个完整日与此前 147 个完整日）、
/// 三十七期近154天对照（近 154 个完整日与此前 154 个完整日）、
/// 三十八期近161天对照（近 161 个完整日与此前 161 个完整日）、
/// 三十九期近168天对照（近 168 个完整日与此前 168 个完整日）
/// 明确区分。175 天窗约二十五周，长于 28 天、30 天、35 天、
/// 42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天、161 天与 168 天窗：比 168 天通常记录更多、稍稳一些，比 30 天
/// 记录更多但更不贴近最近；占比仍可能被连续二十二二十三周的
/// 结论左右，只看个大概，文案明示。窗口之前、今天
/// 与未来的逐日结论单列计数并排除；同日多条结论
/// 只取最晚一条，避免同一天重复计数；零点锚定的
/// 逐日结论归日明确，按该日所在段正常计入。
///
/// 口径不变：逐日结论是分类结论、没有数值负荷量，
/// 只数天数与占比，不生成压力分或恢复分，也不报
/// 中位数；逐日结论是心率变异性、静息心率与睡眠
/// 信号的估算，不是压力诊断；可判断日 = 偏负荷+
/// 偏轻松+不一致+平常范围（恢复日也计可判断天数），
/// 依据不足与无记录不进分母。两段相差用未四舍五入
/// 占比之差，只描述信号构成，并可能与作息、活动量
/// 和佩戴有关，不证明身体变化、不判断哪段更好；
/// 任一段无可判断日时明说不能对照、不报相差、不填
/// 零，没记录不等于那段没有负荷或没有恢复，也不
/// 等于正常。两段可判断天数不同时，记录少的一段
/// 占比易被单日结论左右，文案明示。
public enum StressDeepeningPhase40 {

    /// 每段天数：近 175 个完整日、此前 175 个完整日。
    public static let segmentDays = 175

    /// 段顺序固定：近175天、此前175天。
    public static let segmentLabels = ["近175天", "此前175天"]

    public struct Segment: Equatable, Sendable {
        public let label: String
        /// 该段有逐日结论的天数（同日多条只算一天）。
        public let conclusionDays: Int
        public let strainDays: Int
        /// 恢复日 = 信号一致偏轻松的天数。
        public let easeDays: Int
        public let typicalDays: Int
        public let mixedDays: Int
        /// 可判断天数含恢复日。
        public let judgedDays: Int
        /// 依据不足或无有效结论的天数，不进分母。
        public let unjudgedDays: Int
        public var strainSharePercent: Double? {
            judgedDays > 0
                ? Double(strainDays) / Double(judgedDays) * 100 : nil
        }
        public var easeSharePercent: Double? {
            judgedDays > 0
                ? Double(easeDays) / Double(judgedDays) * 100 : nil
        }
    }

    // MARK: - 分布近175天对照

    public struct DistributionRolling175: Equatable, Sendable {
        /// 固定顺序：近175天、此前175天。
        public let segments: [Segment]
        /// 窗口之前结论条数（已排除）。
        public let outsideWindow: Int
        /// 今天的结论条数（今天还没过完，已排除）。
        public let todayCount: Int
        /// 时间在未来的结论条数（已排除）。
        public let futureCount: Int

        public var textLines: [String] {
            var lines = ["分布近175天对照（近175个完整日与此前"
                + "175个完整日滚动对照，今天不进窗口，不是按"
                + "自然周切分，也不是压力分；175天窗约二十五周、"
                + "比168天稍稳、比30天记录更多但更不贴近最近，"
                + "占比仍可能被连续二十二二十三周的结论左右，只看个大概；"
                + "逐日结论是心率"
                + "变异性、静息心率与睡眠信号的估算，不是"
                + "压力诊断）："]
            for segment in segments {
                if let share = segment.strainSharePercent {
                    lines.append("\(segment.label)：偏负荷 "
                        + "\(segment.strainDays) 天（约占 "
                        + "\(fmt(share))%）、恢复 "
                        + "\(segment.easeDays) 天、平常 "
                        + "\(segment.typicalDays) 天、不一致 "
                        + "\(segment.mixedDays) 天（可判断 "
                        + "\(segment.judgedDays) 天）。")
                } else {
                    lines.append("\(segment.label)：暂无可判断的"
                        + "逐日结论，暂不能判断逐日结论分布"
                        + "（没记录不等于那段没有负荷，"
                        + "也不等于正常）。")
                }
            }
            lines.append(comparisonLine(
                segments: segments,
                share: { $0.strainSharePercent },
                subject: "偏负荷占比",
                missingNote: "没记录不等于那段没有负荷"))
            lines.append("依据不足与无记录日不进分母；逐日结论"
                + "只有分类、没有数值负荷量，不编负荷分；相差只"
                + "描述信号构成，可能与作息、活动量和佩戴"
                + "有关，不证明身体变化，也不判断哪段更好。")
            lines += tailLines(outsideWindow: outsideWindow,
                               todayCount: todayCount,
                               futureCount: futureCount)
            return lines
        }
    }

    public static func distributionRolling175(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> DistributionRolling175 {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return DistributionRolling175(segments: scan.segments,
                               outsideWindow: scan.outsideWindow,
                               todayCount: scan.todayCount,
                               futureCount: scan.futureCount)
    }

    // MARK: - 恢复近175天对照

    public struct RecoveryRolling175: Equatable, Sendable {
        /// 固定顺序：近175天、此前175天。
        public let segments: [Segment]
        /// 窗口之前结论条数（已排除）。
        public let outsideWindow: Int
        /// 今天的结论条数（今天还没过完，已排除）。
        public let todayCount: Int
        /// 时间在未来的结论条数（已排除）。
        public let futureCount: Int

        public var textLines: [String] {
            var lines = ["恢复近175天对照（近175个完整日与此前"
                + "175个完整日滚动对照，今天不进窗口，不是按"
                + "自然周切分；175天窗约二十五周、比168天稍稳、"
                + "比30天记录更多但更不贴近最近，占比仍可能被"
                + "连续二十二二十三周的结论左右，只看个大概；恢复日指信号一致"
                + "偏轻松，不是"
                + "恢复分；逐日结论是心率变异性、静息心率与"
                + "睡眠信号的估算，不是压力诊断）："]
            for segment in segments {
                if let share = segment.easeSharePercent {
                    lines.append("\(segment.label)：恢复 "
                        + "\(segment.easeDays) 天、偏负荷 "
                        + "\(segment.strainDays) 天（可判断 "
                        + "\(segment.judgedDays) 天，恢复约占 "
                        + "\(fmt(share))%）。")
                } else {
                    lines.append("\(segment.label)：暂无可判断的"
                        + "逐日结论，暂不能判断恢复占比"
                        + "（没记录不等于那段没有恢复，"
                        + "也不等于正常）。")
                }
            }
            lines.append(comparisonLine(
                segments: segments,
                share: { $0.easeSharePercent },
                subject: "恢复占比",
                missingNote: "没记录不等于那段没有恢复"))
            lines.append("没有记录或依据不足的日子不算恢复日，"
                + "也不等于没有恢复；相差只描述信号构成，"
                + "不代表身体状态好坏，也不判断哪段更好。")
            lines += tailLines(outsideWindow: outsideWindow,
                               todayCount: todayCount,
                               futureCount: futureCount)
            return lines
        }
    }

    public static func recoveryRolling175(
        days: [RecoveryHistory.Day], now: Date,
        calendar: Calendar = .current
    ) -> RecoveryRolling175 {
        let scan = scanDays(days: days, now: now, calendar: calendar)
        return RecoveryRolling175(segments: scan.segments,
                                 outsideWindow: scan.outsideWindow,
                                 todayCount: scan.todayCount,
                                 futureCount: scan.futureCount)
    }

    // MARK: - 内部计算

    private struct Counts {
        var conclusionDays = 0
        var strain = 0
        var ease = 0
        var typical = 0
        var mixed = 0
        var judged = 0
        var unjudged = 0

        mutating func add(_ verdict: RecoveryComposition.Verdict?) {
            conclusionDays += 1
            switch verdict {
            case .consistentStrain:
                strain += 1
                judged += 1
            case .consistentEase:
                ease += 1
                judged += 1
            case .allTypical:
                typical += 1
                judged += 1
            case .mixed:
                mixed += 1
                judged += 1
            case .insufficient, nil:
                unjudged += 1
            }
        }
    }

    private struct Scan {
        let segments: [Segment]
        let outsideWindow: Int
        let todayCount: Int
        let futureCount: Int
    }

    /// 扫一遍逐日结论：近段为 [今日-175 天, 今日)、
    /// 此前段为 [今日-350 天, 今日-175 天)；窗口之前、
    /// 今天与未来单列计数排除；同日多条只取最晚一条。
    /// 零点锚点归日明确，按该日所在段正常计入。
    private static func scanDays(days: [RecoveryHistory.Day], now: Date,
                                 calendar: Calendar) -> Scan {
        let today = calendar.startOfDay(for: now)
        let recentStart = calendar.date(byAdding: .day,
                                        value: -segmentDays,
                                        to: today) ?? today
        let priorStart = calendar.date(byAdding: .day,
                                       value: -2 * segmentDays,
                                       to: today) ?? today
        var outside = 0
        var todayCount = 0
        var futureCount = 0
        var latestByDay: [Date: RecoveryHistory.Day] = [:]
        for entry in days {
            if entry.date > now {
                futureCount += 1
                continue
            }
            let day = calendar.startOfDay(for: entry.date)
            if day >= today {
                todayCount += 1
                continue
            }
            guard day >= priorStart else {
                outside += 1
                continue
            }
            if let existing = latestByDay[day] {
                if entry.date >= existing.date {
                    latestByDay[day] = entry
                }
            } else {
                latestByDay[day] = entry
            }
        }
        var recent = Counts()
        var prior = Counts()
        for (day, entry) in latestByDay {
            if day >= recentStart {
                recent.add(entry.verdict)
            } else {
                prior.add(entry.verdict)
            }
        }
        let segments = zip(segmentLabels, [recent, prior]).map {
            label, counts in
            Segment(label: label,
                    conclusionDays: counts.conclusionDays,
                    strainDays: counts.strain,
                    easeDays: counts.ease,
                    typicalDays: counts.typical,
                    mixedDays: counts.mixed,
                    judgedDays: counts.judged,
                    unjudgedDays: counts.unjudged)
        }
        return Scan(segments: segments, outsideWindow: outside,
                    todayCount: todayCount, futureCount: futureCount)
    }

    /// 两段对照：相差用未四舍五入占比之差、渲染一位
    /// 小数个百分点；任一段无可判断日时不能对照、
    /// 不报相差；两段可判断天数不同时明示记录少的一段
    /// 占比易被单日结论左右。
    private static func comparisonLine(
        segments: [Segment], share: (Segment) -> Double?,
        subject: String, missingNote: String
    ) -> String {
        guard segments.count == 2,
              let recentShare = share(segments[0]),
              let priorShare = share(segments[1]) else {
            let missing = segments
                .filter { share($0) == nil }
                .map(\.label).joined(separator: "、")
            return "\(missing)暂无可判断记录，两段不能对照"
                + "\(subject)，不报相差；\(missingNote)，"
                + "也不等于正常。"
        }
        let difference = recentShare - priorShare
        var line: String
        if fmtPoint(abs(difference)) == "0.0" {
            line = "两段\(subject)相同（约占 \(fmt(recentShare))%）。"
        } else if difference > 0 {
            line = "近175天\(subject)比此前175天高约 "
                + "\(fmtPoint(difference)) 个百分点。"
        } else {
            line = "近175天\(subject)比此前175天低约 "
                + "\(fmtPoint(-difference)) 个百分点。"
        }
        if segments[0].judgedDays != segments[1].judgedDays {
            line += "两段可判断天数不同，记录少的一段占比"
                + "易被单日结论左右。"
        }
        return line
    }

    private static func fmt(_ value: Double) -> String {
        String(format: "%.0f", value)
    }

    private static func fmtPoint(_ value: Double) -> String {
        String(format: "%.1f", value)
    }

    private static func tailLines(outsideWindow: Int,
                                  todayCount: Int,
                                  futureCount: Int) -> [String] {
        var parts: [String] = []
        if outsideWindow > 0 {
            parts.append("有 \(outsideWindow) 条逐日结论在"
                + "近350天窗口之前")
        }
        if todayCount > 0 {
            parts.append("有 \(todayCount) 条是今天的结论"
                + "（今天还没过完，不进对照）")
        }
        if futureCount > 0 {
            parts.append("有 \(futureCount) 条结论时间在未来"
                + "（多半是设备时间问题）")
        }
        guard !parts.isEmpty else { return [] }
        return ["另" + parts.joined(separator: "；") + "，未计入。"]
    }
}
