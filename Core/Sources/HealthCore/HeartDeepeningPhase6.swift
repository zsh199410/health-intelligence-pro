import Foundation

// Build 102 线A：心脏六期（心率年龄分布、血氧年龄分布）。
// 口径：输入均为日值趋势点，先按自然日取日中位数，再按记录距今天数
// 分四档（近 7 天 0–6 / 7–29 天前 / 30–89 天前 / 90 天及以上前）。
// 年龄只说明记录新不新，档间差不证明身体变化；心率日均含活动时段，
// 血氧日均含白天采样、最低日均不是夜间最低值；无记录不填零、
// 不冒充正常；只和自己的历史比，不套外部阈值，不作诊断。
// 页面只读近 400 天，更早记录不在分布内。

private func heartPhase6Median(_ values: [Double]) -> Double? {
    let sorted = values.filter { $0.isFinite }.sorted()
    guard !sorted.isEmpty else { return nil }
    let middle = sorted.count / 2
    if sorted.count % 2 == 1 { return sorted[middle] }
    return (sorted[middle - 1] + sorted[middle]) / 2
}

/// 按自然日分组取日中位数，并算每条日记录距今天数；未来点单独计数。
private func heartPhase6DailyAges(_ points: [TrendPoint], now: Date,
                                  calendar: Calendar)
    -> (days: [(age: Int, value: Double)], futureExcluded: Int) {
    var byDay: [Date: [Double]] = [:]
    var future = 0
    for point in points where point.value.isFinite && point.value > 0 {
        if point.recordedAt > now { future += 1; continue }
        byDay[calendar.startOfDay(for: point.recordedAt), default: []]
            .append(point.value)
    }
    let today = calendar.startOfDay(for: now)
    let days = byDay.compactMap { day, values -> (age: Int, value: Double)? in
        guard let median = heartPhase6Median(values),
              let age = calendar.dateComponents([.day], from: day,
                                                to: today).day,
              age >= 0 else { return nil }
        return (age: age, value: median)
    }.sorted { $0.age < $1.age }
    return (days, future)
}

private let heartPhase6BucketLabels = ["近 7 天", "7–29 天前",
                                       "30–89 天前", "90 天及以上前"]

private func heartPhase6BucketIndex(age: Int) -> Int {
    switch age {
    case 0...6: return 0
    case 7...29: return 1
    case 30...89: return 2
    default: return 3
    }
}

// MARK: - 心率年龄分布

/// 心率日均按记录年龄四档分布，近 7 天与 90 天及以上前对照。
/// 日均含活动时段，档间差多与活动量、气温和佩戴有关，
/// 不代表心脏好坏；没有记录不等于心率正常。
public struct HeartRateAgeDistribution: Sendable {
    public struct Bucket: Equatable, Sendable, Identifiable {
        public let index: Int
        public let recordedDays: Int
        public let sharePercent: Double
        public let medianDaily: Double?
        public var id: Int { index }
        public var label: String { heartPhase6BucketLabels[index] }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            return String(format: "%@：有记录 %d 天（占 %.0f%%）· 日均中位数 %.0f 次/分",
                          label, recordedDays, sharePercent, medianDaily)
        }
    }

    public let buckets: [Bucket]
    public let totalDays: Int
    public let latestAgeDays: Int?
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalDays > 0, let latestAgeDays else {
            var text = "近 400 天没有可读取的日均心率记录，年龄分布无从对照。没有记录不代表心率正常，只是没测或没同步。"
            if futureExcluded > 0 {
                text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
            }
            return text
        }
        var text = "最近一次日均心率记录在 \(latestAgeDays) 天前，近 400 天共 \(totalDays) 天有记录。"
        let recent = buckets[0]
        let oldest = buckets[3]
        if recent.recordedDays >= 3, oldest.recordedDays >= 3,
           let recentMedian = recent.medianDaily,
           let oldestMedian = oldest.medianDaily {
            let diff = recentMedian - oldestMedian
            if abs(diff) < 2 {
                text += String(format: "近 7 天日均中位数 %.0f 次/分，与 90 天及以上前比基本接近（差 %.0f 次/分）。",
                               recentMedian, diff)
            } else if diff > 0 {
                text += String(format: "近 7 天日均中位数 %.0f 次/分，比 90 天及以上前高约 %.0f 次/分。",
                               recentMedian, diff)
            } else {
                text += String(format: "近 7 天日均中位数 %.0f 次/分，比 90 天及以上前低约 %.0f 次/分。",
                               recentMedian, -diff)
            }
        } else {
            text += "近 7 天与 90 天及以上前各满 3 天记录才对照，目前还不够，先逐档看。"
        }
        text += "年龄只说明记录新不新；日均含活动时段，档间差多与活动量、气温和佩戴有关，不证明身体变化、不代表心脏好坏。页面只读近 400 天，更早记录不在分布内。"
        if futureExcluded > 0 {
            text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> HeartRateAgeDistribution {
        let (days, future) = heartPhase6DailyAges(points, now: now,
                                                  calendar: calendar)
        let total = days.count
        let buckets = (0..<4).map { index -> Bucket in
            let values = days.filter {
                heartPhase6BucketIndex(age: $0.age) == index
            }.map(\.value)
            return Bucket(index: index, recordedDays: values.count,
                          sharePercent: total > 0
                              ? Double(values.count) / Double(total) * 100 : 0,
                          medianDaily: heartPhase6Median(values))
        }
        return HeartRateAgeDistribution(buckets: buckets, totalDays: total,
                                        latestAgeDays: days.first?.age,
                                        futureExcluded: future)
    }
}

// MARK: - 血氧年龄分布

/// 血氧日均按记录年龄四档分布，近 7 天与 90 天及以上前对照。
/// 日均含白天采样，最低日均不是夜间最低值；档间差不证明身体变化，
/// 没有记录不等于血氧正常，不套外部阈值判断。
public struct OxygenAgeDistribution: Sendable {
    public struct Bucket: Equatable, Sendable, Identifiable {
        public let index: Int
        public let recordedDays: Int
        public let sharePercent: Double
        public let medianDaily: Double?
        public let minDaily: Double?
        public var id: Int { index }
        public var label: String { heartPhase6BucketLabels[index] }
        public var lineText: String {
            guard let medianDaily else { return "\(label)：没有记录" }
            var text = String(format: "%@：有记录 %d 天（占 %.0f%%）· 日均中位数 %.1f%%",
                              label, recordedDays, sharePercent, medianDaily)
            if let minDaily {
                text += String(format: " · 最低日均 %.1f%%", minDaily)
            }
            return text
        }
    }

    public let buckets: [Bucket]
    public let totalDays: Int
    public let latestAgeDays: Int?
    public let futureExcluded: Int

    public var summaryLine: String {
        guard totalDays > 0, let latestAgeDays else {
            var text = "近 400 天没有可读取的血氧日均记录，年龄分布无从对照。没有记录不代表血氧正常，只是没测或没同步。"
            if futureExcluded > 0 {
                text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
            }
            return text
        }
        var text = "最近一次血氧日均记录在 \(latestAgeDays) 天前，近 400 天共 \(totalDays) 天有记录。"
        let recent = buckets[0]
        let oldest = buckets[3]
        if recent.recordedDays >= 3, oldest.recordedDays >= 3,
           let recentMedian = recent.medianDaily,
           let oldestMedian = oldest.medianDaily {
            let diff = recentMedian - oldestMedian
            if abs(diff) < 0.5 {
                text += String(format: "近 7 天日均中位数 %.1f%%，与 90 天及以上前比基本接近（差 %.1f 个百分点）。",
                               recentMedian, diff)
            } else if diff > 0 {
                text += String(format: "近 7 天日均中位数 %.1f%%，比 90 天及以上前高约 %.1f 个百分点。",
                               recentMedian, diff)
            } else {
                text += String(format: "近 7 天日均中位数 %.1f%%，比 90 天及以上前低约 %.1f 个百分点。",
                               recentMedian, -diff)
            }
        } else {
            text += "近 7 天与 90 天及以上前各满 3 天记录才对照，目前还不够，先逐档看。"
        }
        text += "年龄只说明记录新不新；日均含白天采样，最低日均不是夜间最低值，档间差不证明身体变化，只和自己的历史比，不套外部阈值判断。页面只读近 400 天，更早记录不在分布内。"
        if futureExcluded > 0 {
            text += "另有 \(futureExcluded) 条记录时间在未来，未计入。"
        }
        return text
    }

    public static func summarize(points: [TrendPoint], now: Date = Date(),
                                 calendar: Calendar = .current)
        -> OxygenAgeDistribution {
        let (days, future) = heartPhase6DailyAges(points, now: now,
                                                  calendar: calendar)
        let total = days.count
        let buckets = (0..<4).map { index -> Bucket in
            let values = days.filter {
                heartPhase6BucketIndex(age: $0.age) == index
            }.map(\.value)
            return Bucket(index: index, recordedDays: values.count,
                          sharePercent: total > 0
                              ? Double(values.count) / Double(total) * 100 : 0,
                          medianDaily: heartPhase6Median(values),
                          minDaily: values.min())
        }
        return OxygenAgeDistribution(buckets: buckets, totalDays: total,
                                     latestAgeDays: days.first?.age,
                                     futureExcluded: future)
    }
}
