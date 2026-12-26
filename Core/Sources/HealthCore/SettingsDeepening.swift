import Foundation

/// Build 79 线B：设置页深化纯逻辑。
/// 通知偏好只保存在本机（AppStorage），本模块只负责汇总与校验，
/// 不申请系统通知权限、不承诺提醒一定送达——系统权限与勿扰模式
/// 仍由 iOS 决定，文案如实说明。
public struct NotificationPreferences: Equatable {
    public var pulseReminder: Bool
    public var weeklyReportReminder: Bool
    public var updateReminder: Bool
    /// 安静时段起止小时（0–23，整点）。start == end 表示未设置安静时段。
    public var quietStartHour: Int
    public var quietEndHour: Int

    public init(pulseReminder: Bool = false,
                weeklyReportReminder: Bool = false,
                updateReminder: Bool = true,
                quietStartHour: Int = 23,
                quietEndHour: Int = 7) {
        self.pulseReminder = pulseReminder
        self.weeklyReportReminder = weeklyReportReminder
        self.updateReminder = updateReminder
        self.quietStartHour = Self.clampHour(quietStartHour)
        self.quietEndHour = Self.clampHour(quietEndHour)
    }

    public static func clampHour(_ hour: Int) -> Int {
        min(23, max(0, hour))
    }

    public var enabledCount: Int {
        [pulseReminder, weeklyReportReminder, updateReminder]
            .filter { $0 }.count
    }

    public var hasQuietHours: Bool { quietStartHour != quietEndHour }

    /// 安静时段时长（小时，跨午夜正确）；未设置返回 0。
    public var quietDurationHours: Int {
        guard hasQuietHours else { return 0 }
        if quietEndHour > quietStartHour {
            return quietEndHour - quietStartHour
        }
        return 24 - quietStartHour + quietEndHour
    }

    public func isQuiet(hour: Int) -> Bool {
        guard hasQuietHours else { return false }
        let h = Self.clampHour(hour)
        if quietStartHour < quietEndHour {
            return h >= quietStartHour && h < quietEndHour
        }
        return h >= quietStartHour || h < quietEndHour
    }

    public var quietText: String {
        guard hasQuietHours else { return "未设置安静时段" }
        return "安静时段 \(quietStartHour):00–\(quietEndHour):00（共 \(quietDurationHours) 小时）"
    }

    public var summaryText: String {
        if enabledCount == 0 {
            return "三类提醒均已关闭；偏好只保存在本机，重新打开后仍受系统通知权限与勿扰模式影响。"
        }
        var names: [String] = []
        if pulseReminder { names.append("把脉复测") }
        if weeklyReportReminder { names.append("周报") }
        if updateReminder { names.append("版本更新") }
        return "已开启 \(enabledCount) 类提醒（\(names.joined(separator: "、"))）；\(quietText)。偏好只保存在本机，实际送达仍受系统通知权限与勿扰模式影响。"
    }
}

/// 数据保留策略说明：逐类写清保留到什么时候、谁能删、删了影响什么。
/// 只做说明，不新增任何自动删除行为。
public struct DataRetentionRow: Equatable {
    public let title: String
    public let retention: String
    public let detail: String

    public init(title: String, retention: String, detail: String) {
        self.title = title
        self.retention = retention
        self.detail = detail
    }
}

public enum DataRetentionPolicy {
    public static let rows: [DataRetentionRow] = [
        DataRetentionRow(
            title: "健康日志",
            retention: "保留到你手动清空",
            detail: "存放在 App 私有目录，不会自动过期；清空只影响本应用日志，不删除 Apple 健康中的测量数据。"),
        DataRetentionRow(
            title: "把脉档案与报告",
            retention: "保留到你手动删除",
            detail: "用于个人基线与复测对比；删除后基线天数会相应减少，不足时报告会明说还差几天。"),
        DataRetentionRow(
            title: "Apple 健康数据",
            retention: "由 Apple 健康管理",
            detail: "本应用只读不写；卸载本应用不会删除手表与 Apple 健康中的原始记录。"),
        DataRetentionRow(
            title: "导出的报告与备份文件",
            retention: "临时文件，可随时清理",
            detail: "PDF、备份与下载的安装包属于临时产物，可在「本机存储」清理，需要时重新生成或下载。"),
        DataRetentionRow(
            title: "本地备份（你保存的副本）",
            retention: "由你保管",
            detail: "备份文件保存在你选择的位置，本应用不会自动上传或删除；导入前会预检，失败全回滚。"),
        DataRetentionRow(
            title: "设置与偏好",
            retention: "保留到卸载或重置",
            detail: "主题、通知偏好等只保存在本机，不含健康数值。"),
    ]

    public static let summaryText =
        "本应用不设自动过期删除：你的日志与把脉档案保留到你手动删除；只有导出的报告、备份与安装包等临时文件可一键清理。"
}

/// 关于页版本历史：只记已交付构建的主要变化，当前构建单独标记。
/// 未交付/未验证的构建不写入，避免把计划当历史。
public struct VersionHistoryEntry: Equatable {
    public let build: Int
    public let highlights: String

    public init(build: Int, highlights: String) {
        self.build = build
        self.highlights = highlights
    }
}

public enum VersionHistory {
    public static let entries: [VersionHistoryEntry] = [
        VersionHistoryEntry(build: 78, highlights: "记录深化（日志月统计、标签趋势）与报告深化（月报趋势对比、导出前检查）"),
        VersionHistoryEntry(build: 77, highlights: "心脏深化（落区停留、静息趋势）与今日深化（目标进度、周对比、新鲜度）"),
        VersionHistoryEntry(build: 76, highlights: "把脉证据分级、个人脉率基线带；睡眠月历翻月与睡眠债恢复计划"),
        VersionHistoryEntry(build: 75, highlights: "压力日夜分布与恢复依据历史；授权自检、数据覆盖与存储清理"),
        VersionHistoryEntry(build: 74, highlights: "心电构成变化、记录检索、备份导入预检与回滚、周报 PDF"),
        VersionHistoryEntry(build: 73, highlights: "把脉报告质量分级与复测提醒；作息规律与活动周趋势"),
        VersionHistoryEntry(build: 72, highlights: "把脉门禁修复、个人基线范围带、恢复依据构成"),
        VersionHistoryEntry(build: 71, highlights: "今日英雄区、睡眠洞察、压力分析页、相机恢复重做"),
    ]

    /// 当前构建在历史中的位置文案；不在表内（如更新的构建）如实说明。
    public static func currentText(build: Int?) -> String {
        guard let build else { return "当前构建号不可用" }
        if entries.contains(where: { $0.build == build }) {
            return "当前为 Build \(build)，已在下方历史中标记。"
        }
        if let latest = entries.first, build > latest.build {
            return "当前为 Build \(build)，比下方记录的最新 Build \(latest.build) 更新，历史将在后续版本补齐。"
        }
        return "当前为 Build \(build)，早于下方记录范围。"
    }
}
