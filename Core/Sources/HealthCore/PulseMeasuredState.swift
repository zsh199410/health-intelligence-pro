import Foundation

/// Measurement-first descriptive comparisons, independent of all questionnaire
/// answers. No constitution prediction, medical thresholds or composite score.
public enum PulseMeasuredState {
    public enum Metric: String, CaseIterable, Sendable {
        case restingRate = "静息心率", hrv = "HRV SDNN", respiration = "呼吸频率", oxygen = "血氧", wristTemperature = "睡眠腕温"
        public var unit: String {
            switch self {
            case .restingRate, .respiration: return "次/分"
            case .hrv: return "毫秒"
            case .oxygen: return "%"
            case .wristTemperature: return "°C"
            }
        }
        public var recentHours: Double { self == .oxygen || self == .respiration ? 24 : 36 }
        fileprivate func valid(_ value: Double) -> Bool {
            value.isFinite && value > 0 && (self != .oxygen || value <= 100)
        }
        public var boundary: String {
            switch self {
            case .restingRate: return "独立静息心率记录；活动、睡眠及测量条件可能影响差值。"
            case .hrv: return "手表 SDNN 非本次指尖间期；采样情境可能不同，不生成压力或恢复评分。"
            case .respiration: return "独立呼吸记录，不代表本次即时呼吸或肺功能。"
            case .oxygen: return "独立血氧读数，差值为百分点；不能单独评估器官供氧。"
            case .wristTemperature: return "睡眠腕温不是核心体温；差值不能诊断发热或体质寒热。"
            }
        }
    }
    public struct Comparison: Identifiable, Equatable, Sendable {
        public let metric: Metric
        public let current: PulseHealthTrend.Point
        public let priorIDs: [UUID]
        public let days: Int
        public let median: Double
        public let first: Date
        public let last: Date
        public var id: String { metric.rawValue }
        public var difference: Double { current.value - median }
        public var textLines: [String] {
            func f(_ n: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), n) }
            let direction = difference > 0 ? "较高" : difference < 0 ? "较低" : "相同"
            let unit = metric == .oxygen ? "百分点" : metric.unit
            let dates = ISO8601DateFormatter()
            return [
                "\(metric.rawValue)：\(f(current.value)) \(metric.unit)；过去 \(days) 个独立日的日中位数再取中位数 \(f(median)) \(metric.unit)，本次\(direction) \(f(abs(difference))) \(unit)。",
                "实际来源：\(current.source) · \(dates.string(from: current.start)) – \(dates.string(from: current.end))",
                "历史范围：\(dates.string(from: first)) – \(dates.string(from: last))；当前记录 ID \(current.id.uuidString)",
                metric.boundary + " 个人描述性参照，不是正常范围。"
            ]
        }
    }
    /// Adapter must independently require the same actual device identifier,
    /// source bundle/version, non-manual entries and a complete bounded query.
    public static func compare(metric: Metric, current: PulseHealthTrend.Point,
                               prior: [PulseHealthTrend.Point], through now: Date,
                               calendar: Calendar = .current) -> Comparison? {
        guard metric.valid(current.value), !current.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              now.timeIntervalSince1970.isFinite, current.start.timeIntervalSince1970.isFinite,
              current.end.timeIntervalSince1970.isFinite, current.start <= current.end,
              current.end <= now, now.timeIntervalSince(current.end) <= metric.recentHours * 3600 else { return nil }
        let day = calendar.startOfDay(for: current.end)
        guard let cutoff = calendar.date(byAdding: .day, value: -30, to: day) else { return nil }
        let groups = Dictionary(grouping: prior, by: \.id)
        let clean = groups.values.compactMap { group -> PulseHealthTrend.Point? in
            guard let first = group.first, group.allSatisfy({ $0 == first }), first.id != current.id else { return nil }
            return first
        }.filter {
            metric.valid($0.value) && $0.source == current.source &&
            $0.start.timeIntervalSince1970.isFinite && $0.end.timeIntervalSince1970.isFinite &&
            $0.start >= cutoff && $0.start <= $0.end && $0.end < day
        }
        let daily = Dictionary(grouping: clean, by: { calendar.startOfDay(for: $0.end) })
        func median(_ a: [Double]) -> Double? {
            let values = a.sorted(); guard !values.isEmpty else { return nil }
            return values[(values.count - 1)/2]/2 + values[values.count/2]/2
        }
        guard daily.count >= 7, let middle = median(daily.values.compactMap { median($0.map(\.value)) }),
              let first = clean.map(\.start).min(), let last = clean.map(\.end).max(),
              (current.value - middle).isFinite else { return nil }
        return .init(metric: metric, current: current, priorIDs: clean.map(\.id).sorted { $0.uuidString < $1.uuidString },
                     days: daily.count, median: middle, first: first, last: last)
    }
}
