import Foundation

/// 统一健康数据合同（交接包 HEALTH_DATA_CONTRACT 适配现有架构）。
///
/// 每条记录同时保存指标、数值、单位、样本起止时间、来源、聚合口径、
/// 数据状态与最近成功读取时间。核心原则：
/// - 无记录不是零：缺失时 `value` 为 nil，绝不以 0 代替；
/// - 权限拒绝不是无数据，查询失败不是无记录，陈旧数据不是实时数据；
/// - 状态由纯函数判定，展示文案只陈述事实，不作诊断。
public struct HealthMetricRecord: Codable, Identifiable, Equatable, Sendable {

    public enum Source: String, Codable, Sendable {
        case healthKit
        case appleWatch
        case iPhoneCameraPPG
        case userReported
        case derived

        public var title: String {
            switch self {
            case .healthKit: return "Apple 健康"
            case .appleWatch: return "Apple Watch"
            case .iPhoneCameraPPG: return "手机把脉"
            case .userReported: return "手动记录"
            case .derived: return "本机推导"
            }
        }
    }

    public enum Aggregation: String, Codable, Sendable {
        case sample
        case mean
        case median
        case sum
        case minimum
        case maximum
        case stage

        public var title: String {
            switch self {
            case .sample: return "单次记录"
            case .mean: return "平均"
            case .median: return "中位数"
            case .sum: return "累计"
            case .minimum: return "最小"
            case .maximum: return "最大"
            case .stage: return "阶段"
            }
        }
    }

    public enum Status: String, Codable, Sendable {
        case available
        case partial
        case missing
        case denied
        case unavailable
        case stale
        case failed
        case lowQuality

        public var title: String {
            switch self {
            case .available: return "有记录"
            case .partial: return "部分记录"
            case .missing: return "暂无数据"
            case .denied: return "未授权"
            case .unavailable: return "不可用"
            case .stale: return "数据可能已过期"
            case .failed: return "读取失败"
            case .lowQuality: return "质量不足"
            }
        }

        /// 该状态下数值是否可以作为测量结果展示。
        /// 过期数据保留数值但必须带过期提示；缺失/拒绝/失败/低质量不展示数值。
        public var showsValue: Bool {
            switch self {
            case .available, .partial, .stale: return true
            case .missing, .denied, .unavailable, .failed, .lowQuality: return false
            }
        }
    }

    public let id: UUID
    /// 稳定指标标识，如 "restingHeartRate"、"hrv"、"sleepDuration"。
    public let metric: String
    /// 数值；缺失为 nil，不以 0 代替。非有限值在构造时被丢弃为 nil。
    public let value: Double?
    public let unit: String
    public let startDate: Date
    public let endDate: Date
    public let source: Source
    public let aggregation: Aggregation
    public let status: Status
    /// 窗口覆盖率 0...1（有记录天数/窗口天数）；未知为 nil。
    public let coverage: Double?
    /// 最近一次成功读取时间。
    public let updatedAt: Date

    public init(id: UUID = UUID(),
                metric: String,
                value: Double?,
                unit: String,
                startDate: Date,
                endDate: Date,
                source: Source,
                aggregation: Aggregation = .sample,
                status: Status,
                coverage: Double? = nil,
                updatedAt: Date = Date()) {
        self.id = id
        self.metric = metric
        self.unit = unit
        self.startDate = startDate
        self.endDate = max(startDate, endDate)
        self.source = source
        self.aggregation = aggregation
        self.coverage = coverage.map { min(1, max(0, $0)) }
        self.updatedAt = updatedAt
        // 合同不变量：不可展示状态不携带数值；声称有值却无值时降为缺失。
        let finiteValue = value.flatMap { $0.isFinite ? $0 : nil }
        if status.showsValue {
            if let finiteValue {
                self.value = finiteValue
                self.status = status
            } else {
                self.value = nil
                self.status = .missing
            }
        } else {
            self.value = nil
            self.status = status
        }
    }

    public var hasDisplayableValue: Bool {
        status.showsValue && value != nil
    }

    /// 按当前时间复核新鲜度：有记录但样本结束时间超过时效时转为过期，
    /// 数值保留并带提示，不冒充实时数据。
    public func effectiveStatus(now: Date, staleAfter: TimeInterval) -> Status {
        guard status == .available || status == .partial else { return status }
        guard staleAfter > 0, now.timeIntervalSince(endDate) > staleAfter else {
            return status
        }
        return .stale
    }

    /// 一行中文状态文案：来源、聚合口径、状态与时间，只陈述事实。
    public func statusLine(now: Date, staleAfter: TimeInterval,
                           calendar: Calendar = .current) -> String {
        let effective = effectiveStatus(now: now, staleAfter: staleAfter)
        let when = Self.dayTimeText(endDate, now: now, calendar: calendar)
        switch effective {
        case .available:
            return "\(source.title) · \(aggregation.title) · 记录于 \(when)"
        case .partial:
            if let coverage {
                let percent = Int((coverage * 100).rounded())
                return "\(source.title) · 部分记录（覆盖约 \(percent)%）· 记录于 \(when)"
            }
            return "\(source.title) · 部分记录 · 记录于 \(when)"
        case .stale:
            return "数据可能已过期 · 最后记录 \(when) · \(source.title)"
        case .missing:
            return "暂无数据（无记录不以 0 代替）"
        case .denied:
            return "未授权读取这一项，去系统设置开启后才会显示"
        case .unavailable:
            return "这台设备暂不支持这一项"
        case .failed:
            return "读取失败，可下拉或点刷新重试"
        case .lowQuality:
            return "这次测量质量不足，已拒测不展示数值"
        }
    }

    private static func dayTimeText(_ date: Date, now: Date,
                                    calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        if calendar.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "今天 HH:mm"
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(date, inSameDayAs: yesterday) {
            formatter.dateFormat = "昨天 HH:mm"
        } else {
            formatter.dateFormat = "M月d日 HH:mm"
        }
        return formatter.string(from: date)
    }
}

/// 数据状态纯判定：输入全部来自真实读取结果，输出唯一状态。
/// 优先级：不可用 > 未授权 > 读取失败 > 质量不足 > 无记录 > 过期 > 部分 > 有记录。
public enum HealthDataStatusResolver {

    public static func resolve(value: Double?,
                               isAvailable: Bool = true,
                               isAuthorized: Bool = true,
                               readFailed: Bool = false,
                               qualitySufficient: Bool = true,
                               coverage: Double? = nil,
                               latestSampleEnd: Date? = nil,
                               now: Date = Date(),
                               staleAfter: TimeInterval = 48 * 3600) -> HealthMetricRecord.Status {
        if !isAvailable { return .unavailable }
        if !isAuthorized { return .denied }
        if readFailed { return .failed }
        guard let value, value.isFinite else { return .missing }
        if !qualitySufficient { return .lowQuality }
        if let latestSampleEnd, staleAfter > 0,
           now.timeIntervalSince(latestSampleEnd) > staleAfter {
            return .stale
        }
        if let coverage, coverage < 1 { return .partial }
        return .available
    }

    /// 由现有 MetricReading 构造合同记录；无读数时按失败/缺失判定，
    /// 不编造数值与时间（时间取 now 仅作状态占位，文案不展示）。
    public static func record(metric: String,
                              reading: MetricReading?,
                              unit: String,
                              source: HealthMetricRecord.Source = .healthKit,
                              aggregation: HealthMetricRecord.Aggregation = .sample,
                              readFailed: Bool = false,
                              coverage: Double? = nil,
                              now: Date = Date(),
                              staleAfter: TimeInterval = 48 * 3600) -> HealthMetricRecord {
        let status = resolve(value: reading?.value,
                             readFailed: readFailed,
                             coverage: coverage,
                             latestSampleEnd: reading?.recordedAt,
                             now: now, staleAfter: staleAfter)
        return HealthMetricRecord(
            metric: metric,
            value: status.showsValue ? reading?.value : nil,
            unit: unit,
            startDate: reading?.recordedAt ?? now,
            endDate: reading?.recordedAt ?? now,
            source: source,
            aggregation: aggregation,
            status: status,
            coverage: coverage,
            updatedAt: now)
    }
}
