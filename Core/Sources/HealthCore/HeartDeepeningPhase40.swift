import Foundation

// Build 272 线A：心脏四十期（心率近175天对照、
// 血氧近175天对照）。近 175 个完整日与紧挨着的此前
// 175 个完整日滚动对照，今天不进窗口；不按自然周
// 切分，与七期周历（自然周、周一起始+本周至今）、
// 十五期近30天对照、十六期近7天对照、十七期近14天
// 对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照明确区分；
// 每段 175 天约二十五周，窗口长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天、161 天与 168 天，比 168 天窗
// 记录通常更多、稍稳一些，比 30 天窗记录更多但更不贴近
// 最近，中位数仍可能被连续二十二二十三周的测量左右，文案明示。
// 零点日汇总锚点归日明确，按归日所在段正常计入；
// 350 天窗口之前、今天、
// 未来三类单列计数排除。
//
// 口径不变：两段相差只描述不判哪段更好，差多与
// 作息、活动量和佩戴有关，不证明身体变化、不代表
// 心脏好坏；两段有记录天数不同时，天数少的一段
// 中位数易被单日测量左右；任一段没记录明说不能
// 对照、不填零，没记录不代表那段正常；血氧最低
// 值只是该段记录里的最低一条，只和自己的历史比、
// 不套外部阈值判断。

private func heartPhase40Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 近 175 个完整日与此前 175 个完整日两段扫描结果；
/// 零点日汇总点按归日计入，窗口之前/今天/未来单列。
private struct HeartPhase40Scan {
    let recentValues: [Double]
    let priorValues: [Double]
    let recentRecordedDays: Int
    let priorRecordedDays: Int
    let beforeWindowPoints: Int
    let todayPoints: Int
    let futurePoints: Int
}

private func heartPhase40Scan(_ points: [TrendPoint], now: Date,
                              calendar: Calendar) -> HeartPhase40Scan {
    let today = calendar.startOfDay(for: now)
    let recentStart = calendar.date(byAdding: .day, value: -175,
                                    to: today) ?? today
    let priorStart = calendar.date(byAdding: .day, value: -350,
                                   to: today) ?? today
    var recentValues: [Double] = []
    var priorValues: [Double] = []
    var recentDays: Set<Date> = []
    var priorDays: Set<Date> = []
    var before = 0
    var todayCount = 0
    var future = 0
    for point in points where point.value.isFinite && point.value > 0 {
        let day = calendar.startOfDay(for: point.recordedAt)
        if day < priorStart {
            before += 1
        } else if day < recentStart {
            priorValues.append(point.value)
            priorDays.insert(day)
        } else if day < today {
            recentValues.append(point.value)
            recentDays.insert(day)
        } else if day == today {
            todayCount += 1
        } else {
            future += 1
        }
    }
    return HeartPhase40Scan(
        recentValues: recentValues, priorValues: priorValues,
        recentRecordedDays: recentDays.count,
        priorRecordedDays: priorDays.count,
        beforeWindowPoints: before, todayPoints: todayCount,
        futurePoints: future)
}

private func heartPhase40NotesText(before: Int, today: Int,
                                   future: Int) -> String {
    var parts: [String] = []
    if before > 0 { parts.append("窗口之前 \(before) 条") }
    if today > 0 { parts.append("今天 \(today) 条") }
    if future > 0 { parts.append("未来 \(future) 条") }
    guard !parts.isEmpty else { return "" }
    return parts.joined(separator: "、") + "未计入。"
}

// MARK: - 心率近175天对照

/// 近 175 个完整日与此前 175 个完整日心率中位数与范围对照；
/// 日汇总零点锚点按归日计入。
public struct HeartRateRolling175: Sendable {
    public struct Segment: Equatable, Sendable {
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public let maxValue: Double?
        public func lineText(label: String) -> String {
            guard let medianValue else {
                return "\(label)：暂无记录，暂不能判断该段心率"
                    + "（没记录不代表那段心率正常）"
            }
            var text = String(
                format: "%@：有记录 %d/175 天 · %d 条 · 中位数 %.0f 次/分",
                label, recordedDays, pointCount, medianValue)
            if let minValue, let maxValue {
                text += String(format: " · 范围 %.0f 至 %.0f 次/分",
                               minValue, maxValue)
            }
            return text
        }
    }

    public let recent: Segment
    public let prior: Segment
    public let beforeWindowPoints: Int
    public let todayPoints: Int
    public let futurePoints: Int

    public var summaryLine: String {
        var text = "近 175 个完整日与此前 175 个完整日的心率滚动对照，"
            + "不按自然周切分，和十五期近30天、十六期近7天、十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照口径不同；"
            + "每段 175 天约二十五周，窗口长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天、161 天与 168 天，"
            + "比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，"
            + "中位数仍可能被连续二十二二十三周的测量左右，"
            + "日汇总点按归日计入。"
        if let recentMedian = recent.medianValue,
           let priorMedian = prior.medianValue {
            let difference = recentMedian - priorMedian
            if String(format: "%.0f", difference)
                == String(format: "%.0f", 0.0) {
                text += String(
                    format: "两段中位数相同（%.0f 次/分）。",
                    recentMedian)
            } else {
                text += String(
                    format: "近175天中位数 %.0f 次/分、"
                        + "此前175天 %.0f 次/分，近175天%@约 %.0f 次/分。",
                    recentMedian, priorMedian,
                    difference > 0 ? "高" : "低", abs(difference))
            }
            if recent.recordedDays != prior.recordedDays {
                text += "两段有记录天数不同，"
                    + "天数少的一段中位数易被单日测量左右。"
            }
        } else if recent.medianValue == nil
                    && prior.medianValue == nil {
            text += "两段暂无心率记录，暂不能对照；"
                + "没有记录不代表心率正常，只是没测或没同步。"
        } else if recent.medianValue == nil {
            text += "近175天暂无心率记录，两段不能对照"
                + "（没记录不代表那段心率正常）。"
        } else {
            text += "此前175天暂无心率记录，两段不能对照"
                + "（没记录不代表那段心率正常）。"
        }
        text += "相差只描述，差多与作息、活动量和佩戴有关，"
            + "不证明身体变化、不代表心脏好坏，"
            + "也不判断哪段更好。"
        text += heartPhase40NotesText(
            before: beforeWindowPoints, today: todayPoints,
            future: futurePoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateRolling175 {
        let scan = heartPhase40Scan(points, now: now, calendar: calendar)
        return HeartRateRolling175(
            recent: Segment(
                recordedDays: scan.recentRecordedDays,
                pointCount: scan.recentValues.count,
                medianValue: heartPhase40Median(scan.recentValues),
                minValue: scan.recentValues.min(),
                maxValue: scan.recentValues.max()),
            prior: Segment(
                recordedDays: scan.priorRecordedDays,
                pointCount: scan.priorValues.count,
                medianValue: heartPhase40Median(scan.priorValues),
                minValue: scan.priorValues.min(),
                maxValue: scan.priorValues.max()),
            beforeWindowPoints: scan.beforeWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints)
    }
}

// MARK: - 血氧近175天对照

/// 近 175 个完整日与此前 175 个完整日血氧中位数与
/// 最低值对照；日汇总零点锚点按归日计入。
public struct OxygenRolling175: Sendable {
    public struct Segment: Equatable, Sendable {
        public let recordedDays: Int
        public let pointCount: Int
        public let medianValue: Double?
        public let minValue: Double?
        public let maxValue: Double?
        public func lineText(label: String) -> String {
            guard let medianValue else {
                return "\(label)：暂无记录，暂不能判断该段血氧"
                    + "（没记录不代表那段血氧正常）"
            }
            var text = String(
                format: "%@：有记录 %d/175 天 · %d 条 · 中位数 %.1f%%",
                label, recordedDays, pointCount, medianValue)
            if let minValue, let maxValue {
                text += String(format: " · 最低 %.1f%% · 最高 %.1f%%",
                               minValue, maxValue)
            }
            return text
        }
    }

    public let recent: Segment
    public let prior: Segment
    public let beforeWindowPoints: Int
    public let todayPoints: Int
    public let futurePoints: Int

    public var summaryLine: String {
        var text = "近 175 个完整日与此前 175 个完整日的血氧滚动对照，"
            + "不按自然周切分，和十五期近30天、十六期近7天、十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照口径不同；"
            + "每段 175 天约二十五周，窗口长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天、161 天与 168 天，"
            + "比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，"
            + "中位数仍可能被连续二十二二十三周的测量左右，"
            + "日汇总点按归日计入。"
        if let recentMedian = recent.medianValue,
           let priorMedian = prior.medianValue {
            let difference = recentMedian - priorMedian
            if String(format: "%.1f", difference)
                == String(format: "%.1f", 0.0) {
                text += String(
                    format: "两段中位数相同（%.1f%%）。",
                    recentMedian)
            } else {
                text += String(
                    format: "近175天中位数 %.1f%%、"
                        + "此前175天 %.1f%%，近175天%@约 %.1f%%。",
                    recentMedian, priorMedian,
                    difference > 0 ? "高" : "低", abs(difference))
            }
            if recent.recordedDays != prior.recordedDays {
                text += "两段有记录天数不同，"
                    + "天数少的一段中位数易被单日测量左右。"
            }
        } else if recent.medianValue == nil
                    && prior.medianValue == nil {
            text += "两段暂无血氧记录，暂不能对照；"
                + "没有记录不代表血氧正常，只是没测或没同步。"
        } else if recent.medianValue == nil {
            text += "近175天暂无血氧记录，两段不能对照"
                + "（没记录不代表那段血氧正常）。"
        } else {
            text += "此前175天暂无血氧记录，两段不能对照"
                + "（没记录不代表那段血氧正常）。"
        }
        text += "最低值只是该段记录里的最低一条；"
            + "相差只描述，差不证明身体变化，"
            + "只和自己的历史比，不套外部阈值判断。"
        text += heartPhase40NotesText(
            before: beforeWindowPoints, today: todayPoints,
            future: futurePoints)
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenRolling175 {
        let scan = heartPhase40Scan(points, now: now, calendar: calendar)
        return OxygenRolling175(
            recent: Segment(
                recordedDays: scan.recentRecordedDays,
                pointCount: scan.recentValues.count,
                medianValue: heartPhase40Median(scan.recentValues),
                minValue: scan.recentValues.min(),
                maxValue: scan.recentValues.max()),
            prior: Segment(
                recordedDays: scan.priorRecordedDays,
                pointCount: scan.priorValues.count,
                medianValue: heartPhase40Median(scan.priorValues),
                minValue: scan.priorValues.min(),
                maxValue: scan.priorValues.max()),
            beforeWindowPoints: scan.beforeWindowPoints,
            todayPoints: scan.todayPoints,
            futurePoints: scan.futurePoints)
    }
}
