import Foundation

/// HealthKit 授权四态（P0 稳定性）。
///
/// HealthKit 出于隐私不允许第三方 App 精确判断「读取被拒绝」与
/// 「没有记录」的区别，两者在查询层看起来完全一样。因此四态如实
/// 分开：未决定 / 已授权且有数据 / 已请求但无数据（可能被拒绝或
/// 暂无记录，文案明示两种可能并给出设置入口）/ 读取失败（查询抛错，
/// 与无数据严格分开）。设备不支持单列一态。
public enum HealthAccessState: Equatable {
    case unavailable
    case notDetermined
    case authorizedWithData
    case requestedNoData
    case readFailed

    public var title: String {
        switch self {
        case .unavailable: return "此设备不支持 Apple 健康"
        case .notDetermined: return "尚未授权读取健康记录"
        case .authorizedWithData: return "已授权，正在显示真实记录"
        case .requestedNoData: return "暂无可读取的健康记录"
        case .readFailed: return "健康数据读取失败"
        }
    }

    public var detail: String {
        switch self {
        case .unavailable:
            return "当前设备无法使用 HealthKit，健康数据功能不可用。"
        case .notDetermined:
            return "授权后只读心率、睡眠等记录并在本机处理；没有记录时不会填充模拟数据。"
        case .authorizedWithData:
            return "数据来自 Apple 健康，缺失项保持空状态，不补造数值。"
        case .requestedNoData:
            return "可能尚未授权、已拒绝读取，或手表暂未产生记录。出于隐私保护，系统不允许 App 区分这两种情况；可在「设置 → 健康 → 数据访问与设备」中检查。没有记录不等于身体正常。"
        case .readFailed:
            return "本次查询出错，与「没有记录」不是一回事。请重试；若持续失败，检查 Apple 健康授权后重新读取。"
        }
    }

    /// 纯分类函数，便于单测。`failedCount` 为抛错的指标查询数，
    /// `totalCount` 为本次尝试查询的指标总数。
    public static func classify(isAvailable: Bool,
                                hasRequestedAccess: Bool,
                                hasAnyData: Bool,
                                failedCount: Int,
                                totalCount: Int,
                                sleepReadFailed: Bool) -> HealthAccessState {
        guard isAvailable else { return .unavailable }
        if hasAnyData { return .authorizedWithData }
        // 全部指标查询抛错（且睡眠也失败或无数据）才算读取失败；
        // 部分失败但有数据走 authorizedWithData + 页内错误横幅。
        if totalCount > 0, failedCount >= totalCount, sleepReadFailed || failedCount > 0 {
            return .readFailed
        }
        if !hasRequestedAccess, failedCount == 0 { return .notDetermined }
        if failedCount > 0, !hasRequestedAccess { return .readFailed }
        return .requestedNoData
    }
}

/// 睡眠目标唯一校验口径（F4）：此前 SleepView 步进器与
/// RecoveryInputsStore 用 240–720 分钟，Core 报告却接受
/// 0–1440 分钟，同一目标在不同层结论不一致。统一为 4–12 小时。
public enum SleepTargetPolicy {
    public static let minMinutes: Double = 240
    public static let maxMinutes: Double = 720

    public static func validated(_ minutes: Double?) -> Double? {
        guard let minutes, minutes.isFinite,
              minutes >= minMinutes, minutes <= maxMinutes else { return nil }
        return minutes
    }

    public static func clamped(_ minutes: Double) -> Double {
        min(maxMinutes, max(minMinutes, minutes))
    }
}

/// 跨午夜刷新判定（F1）：上次成功刷新不在今天（本地日历日），
/// 回到前台时必须重读，否则「今日」数据停在昨天。
public enum DayRolloverPolicy {
    public static func needsRefresh(lastRefreshedAt: Date?,
                                    now: Date,
                                    calendar: Calendar = .current) -> Bool {
        guard let lastRefreshedAt else { return true }
        return !calendar.isDate(lastRefreshedAt, inSameDayAs: now)
    }

    /// F3：只有至少一项查询成功完成（有数据，或查询成功但为空）
    /// 才允许推进 lastRefreshedAt；全部抛错时保留旧时间，
    /// 页面继续显示旧数据为过期，而不是假装刚刷新。
    public static func shouldAdvanceRefreshStamp(failedCount: Int,
                                                 totalCount: Int,
                                                 sleepReadFailed: Bool,
                                                 ecgReadFailed: Bool) -> Bool {
        if totalCount > 0, failedCount >= totalCount, sleepReadFailed, ecgReadFailed {
            return false
        }
        return true
    }
}
