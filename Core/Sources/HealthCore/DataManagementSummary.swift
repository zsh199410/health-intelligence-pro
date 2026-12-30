import Foundation

/// Build 75 线B：设置与数据管理的纯逻辑汇总。
///
/// 此前设置页只有「设备支持 / 已发起授权」两个布尔量，用户看不出
/// 授权到底什么状态、35 项指标哪些有记录、本机存了多少东西、
/// 更新检查是什么结论。这里把四件事的判定与文案收进 Core 纯函数：
/// 授权自检、数据覆盖一览、存储占用、更新结论。口径不变：
/// 无记录不是零、读取失败不是无记录、陈旧不冒充实时、
/// 不生成任何综合分，文案只陈述事实。

// MARK: - 授权状态自检

/// 相机权限的系统状态（iOS 层从 AVCaptureDevice 映射进来，
/// Core 不依赖 AVFoundation）。把脉采集依赖后置相机与补光灯，
/// 此前设置页完全不显示相机权限，被拒后只能进采集页才发现。
public enum CameraAccessStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

public struct AuthorizationCheckRow: Equatable, Sendable {
    public enum Action: Equatable, Sendable {
        /// 在 App 内发起 HealthKit 授权流程。
        case requestHealthAccess
        /// 跳系统设置（App 内无法再次弹出已被拒绝的权限）。
        case openSystemSettings
        /// 无需处理。
        case none
    }

    public let title: String
    public let statusText: String
    public let detail: String
    public let action: Action
    /// 是否需要用户处理（决定是否显示处理入口与警示色）。
    public let needsAttention: Bool

    public init(title: String, statusText: String, detail: String,
                action: Action, needsAttention: Bool) {
        self.title = title
        self.statusText = statusText
        self.detail = detail
        self.action = action
        self.needsAttention = needsAttention
    }
}

public enum AuthorizationSelfCheck {
    public static func rows(healthState: HealthAccessState,
                            cameraStatus: CameraAccessStatus) -> [AuthorizationCheckRow] {
        [healthRow(healthState), cameraRow(cameraStatus)]
    }

    static func healthRow(_ state: HealthAccessState) -> AuthorizationCheckRow {
        switch state {
        case .unavailable:
            return AuthorizationCheckRow(
                title: "Apple 健康读取", statusText: "此设备不支持",
                detail: "当前设备无法使用 HealthKit，健康数据功能不可用。",
                action: .none, needsAttention: true)
        case .notDetermined:
            return AuthorizationCheckRow(
                title: "Apple 健康读取", statusText: "尚未授权",
                detail: "授权后只读心率、睡眠等记录并在本机处理；没有记录时不会填充模拟数据。",
                action: .requestHealthAccess, needsAttention: true)
        case .authorizedWithData:
            return AuthorizationCheckRow(
                title: "Apple 健康读取", statusText: "已授权，有真实记录",
                detail: "数据来自 Apple 健康，缺失项保持空状态，不补造数值。",
                action: .none, needsAttention: false)
        case .requestedNoData:
            // HealthKit 不允许区分「被拒绝」与「暂无记录」，如实并列。
            return AuthorizationCheckRow(
                title: "Apple 健康读取", statusText: "暂无可读取记录",
                detail: "可能尚未授权、已拒绝读取，或手表暂未产生记录；系统不允许 App 区分这两种情况，可在系统设置中检查。没有记录不等于身体正常。",
                action: .openSystemSettings, needsAttention: true)
        case .readFailed:
            return AuthorizationCheckRow(
                title: "Apple 健康读取", statusText: "读取失败",
                detail: "本次查询出错，与「没有记录」不是一回事。请重新读取；若持续失败，检查系统设置中的健康授权。",
                action: .requestHealthAccess, needsAttention: true)
        }
    }

    static func cameraRow(_ status: CameraAccessStatus) -> AuthorizationCheckRow {
        switch status {
        case .notDetermined:
            return AuthorizationCheckRow(
                title: "相机（把脉采集）", statusText: "尚未询问",
                detail: "首次进入把脉采集时系统会询问；只用于指尖光学信号采集，不拍照保存。",
                action: .none, needsAttention: false)
        case .authorized:
            return AuthorizationCheckRow(
                title: "相机（把脉采集）", statusText: "已授权",
                detail: "把脉采集可使用后置相机与补光灯。",
                action: .none, needsAttention: false)
        case .denied:
            return AuthorizationCheckRow(
                title: "相机（把脉采集）", statusText: "已被拒绝",
                detail: "把脉采集无法启动。App 内无法再次弹出询问，需在系统设置中重新允许相机。",
                action: .openSystemSettings, needsAttention: true)
        case .restricted:
            return AuthorizationCheckRow(
                title: "相机（把脉采集）", statusText: "受系统限制",
                detail: "相机被家长控制或设备管理策略限制，把脉采集无法启动。",
                action: .none, needsAttention: true)
        }
    }
}

// MARK: - 数据覆盖一览

/// 单项指标在最近一次刷新中的覆盖状态。年龄分档只陈述
/// 「最近一条记录距今多久」，不判正常异常、不套临床阈值。
public enum MetricCoverageStatus: Equatable, Sendable {
    /// 查询抛错，与无记录严格分开。
    case readFailed
    /// 查询成功但无记录（或未授权，HealthKit 不可区分）。
    case noRecord
    /// 有记录，附距今秒数（未来时间按 0 计，不显示负数）。
    case recorded(ageSeconds: TimeInterval)

    public var title: String {
        switch self {
        case .readFailed: return "读取失败"
        case .noRecord: return "暂无记录"
        case .recorded(let age):
            if age < 3600 { return "近 1 小时内有记录" }
            if age < 86400 { return "今天有记录" }
            if age < 7 * 86400 { return "近 7 天有记录" }
            return "最近记录在 7 天前"
        }
    }
}

public struct MetricCoverageEntry: Equatable, Sendable {
    public let metricID: String
    public let name: String
    public let status: MetricCoverageStatus
    public let recordedAt: Date?

    public init(metricID: String, name: String,
                status: MetricCoverageStatus, recordedAt: Date?) {
        self.metricID = metricID
        self.name = name
        self.status = status
        self.recordedAt = recordedAt
    }
}

public struct MetricCoverageSummary: Equatable, Sendable {
    public let entries: [MetricCoverageEntry]
    public let recordedCount: Int
    public let noRecordCount: Int
    public let readFailedCount: Int
    /// 全部有记录指标中最近一条的时间；无记录时 nil，不填假时间。
    public let freshestRecordedAt: Date?

    public var totalCount: Int { entries.count }

    /// 一行事实汇总，如「35 项指标：28 项有记录，6 项暂无记录，1 项读取失败」。
    /// 某类为 0 时不出现该分句，避免「0 项读取失败」式噪声。
    public var summaryText: String {
        var parts = ["\(recordedCount) 项有记录"]
        if noRecordCount > 0 { parts.append("\(noRecordCount) 项暂无记录") }
        if readFailedCount > 0 { parts.append("\(readFailedCount) 项读取失败") }
        return "\(totalCount) 项指标：" + parts.joined(separator: "，")
    }
}

public enum MetricCoverage {
    /// `catalog` 为指标目录（id + 显示名，顺序即展示顺序）；
    /// `recordedAtByID` 为最近一次刷新读到的最新记录时间；
    /// `failedIDs` 为查询抛错的指标。失败优先于记录：
    /// 本轮抛错时旧记录已过期，不能报「有记录」冒充本轮结果。
    public static func summarize(
        catalog: [(id: String, name: String)],
        recordedAtByID: [String: Date],
        failedIDs: Set<String>,
        now: Date
    ) -> MetricCoverageSummary {
        var entries: [MetricCoverageEntry] = []
        var recorded = 0, missing = 0, failed = 0
        var freshest: Date?
        for item in catalog {
            if failedIDs.contains(item.id) {
                entries.append(MetricCoverageEntry(
                    metricID: item.id, name: item.name,
                    status: .readFailed, recordedAt: recordedAtByID[item.id]))
                failed += 1
            } else if let recordedAt = recordedAtByID[item.id] {
                let age = max(0, now.timeIntervalSince(recordedAt))
                entries.append(MetricCoverageEntry(
                    metricID: item.id, name: item.name,
                    status: .recorded(ageSeconds: age), recordedAt: recordedAt))
                recorded += 1
                if freshest == nil || recordedAt > freshest! { freshest = recordedAt }
            } else {
                entries.append(MetricCoverageEntry(
                    metricID: item.id, name: item.name,
                    status: .noRecord, recordedAt: nil))
                missing += 1
            }
        }
        return MetricCoverageSummary(
            entries: entries, recordedCount: recorded,
            noRecordCount: missing, readFailedCount: failed,
            freshestRecordedAt: freshest)
    }
}

// MARK: - 存储占用与清理

public struct StorageEntry: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// 用户数据（日志、把脉档案等），清理入口绝不触碰。
        case userData
        /// 临时产物（导出的 PDF、备份文件、下载的安装包），可安全清理，
        /// 删掉只是需要时重新生成/下载。
        case temporaryArtifact
    }

    public let name: String
    public let byteCount: Int64
    public let kind: Kind

    public init(name: String, byteCount: Int64, kind: Kind) {
        self.name = name
        self.byteCount = max(0, byteCount)
        self.kind = kind
    }

    public var sizeText: String { StorageSizeText.format(byteCount) }
}

public struct StorageSummary: Equatable, Sendable {
    public let entries: [StorageEntry]
    public let totalBytes: Int64
    /// 可清理部分只统计临时产物，用户数据永不计入。
    public let cleanableBytes: Int64

    public init(entries: [StorageEntry]) {
        self.entries = entries
        self.totalBytes = entries.reduce(0) { $0 + $1.byteCount }
        self.cleanableBytes = entries
            .filter { $0.kind == .temporaryArtifact }
            .reduce(0) { $0 + $1.byteCount }
    }

    public var totalText: String { StorageSizeText.format(totalBytes) }
    public var cleanableText: String { StorageSizeText.format(cleanableBytes) }
}

public enum StorageSizeText {
    /// 固定口径：<1 KB 显示字节，之后 KB/MB/GB 一位小数。
    /// 不用 ByteCountFormatter，避免不同系统版本文案漂移、单测不可控。
    public static func format(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value < 1024 { return "\(Int(value)) B" }
        let units = ["KB", "MB", "GB"]
        var scaled = value / 1024
        var unitIndex = 0
        while scaled >= 1024, unitIndex < units.count - 1 {
            scaled /= 1024
            unitIndex += 1
        }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 1
        formatter.maximumFractionDigits = 1
        formatter.usesGroupingSeparator = true
        let number = formatter.string(from: NSNumber(value: scaled)) ?? "\(scaled)"
        return "\(number) \(units[unitIndex])"
    }
}

// MARK: - 更新检查结论

/// 更新结论三分。此前 NAS 上的 Build 比已安装更旧时，页面仍写
/// 「与当前安装一致」，是假话；这里把更新/相同/更旧分开陈述。
public enum UpdateCheckOutcome: Equatable, Sendable {
    case updateAvailable(remoteBuild: Int)
    case sameBuild(remoteBuild: Int)
    case remoteOlder(remoteBuild: Int)

    public static func classify(installedBuild: Int, remoteBuild: Int) -> UpdateCheckOutcome {
        if remoteBuild > installedBuild { return .updateAvailable(remoteBuild: remoteBuild) }
        if remoteBuild == installedBuild { return .sameBuild(remoteBuild: remoteBuild) }
        return .remoteOlder(remoteBuild: remoteBuild)
    }

    public var title: String {
        switch self {
        case .updateAvailable: return "有新版本"
        case .sameBuild: return "已是最新版"
        case .remoteOlder: return "已是最新版"
        }
    }

    public func detail(installedBuild: Int) -> String {
        switch self {
        case .updateAvailable(let remote):
            return "NAS 上有 Build \(remote)，当前安装 Build \(installedBuild)。"
        case .sameBuild(let remote):
            return "NAS 最新 Build \(remote)，与当前安装一致。"
        case .remoteOlder(let remote):
            return "当前安装 Build \(installedBuild)，比 NAS 上的 Build \(remote) 更新，无需下载。"
        }
    }
}

public enum LastCheckedText {
    /// 「上次检查」相对时间。此前 lastCheckedAt 只存不显示，
    /// 用户无从判断结论是不是刚才的。未来时间（时钟回拨）按刚刚计。
    public static func text(lastCheckedAt: Date?, now: Date) -> String {
        guard let lastCheckedAt else { return "尚未检查过" }
        let seconds = max(0, now.timeIntervalSince(lastCheckedAt))
        if seconds < 60 { return "上次检查：刚刚" }
        if seconds < 3600 { return "上次检查：\(Int(seconds / 60)) 分钟前" }
        if seconds < 86400 { return "上次检查：\(Int(seconds / 3600)) 小时前" }
        return "上次检查：\(Int(seconds / 86400)) 天前"
    }
}
