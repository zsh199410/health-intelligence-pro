import Foundation
import HealthCore

/// Build 75 线B：本机存储盘点与临时文件清理。
///
/// 此前设置页只显示健康日志条数，用户看不出 App 在本机存了多少、
/// 哪些能删。导出的 PDF/备份/长图与下载的安装包都写在临时目录，
/// 从不清理，装几次更新就攒下几十 MB。这里只盘点已知目录与
/// 已知临时文件前缀：用户数据目录只报大小、永不删除；清理只删
/// 临时产物（需要时可重新生成/下载），逐个失败如实计数不假装全清。
enum AppStorageInspector {
    /// Application Support 下的已知用户数据目录（显示名, 目录名）。
    private static let userDataDirectories: [(name: String, folder: String)] = [
        ("健康日志", "PrivateJournal"),
        ("把脉档案", "PulseArchive"),
        ("把脉评估快照", "PulseAssessmentSnapshots"),
        ("体质评分与问卷", "ConstitutionStandardScore"),
        ("体质观察记录", "ConstitutionObservation"),
        ("恢复输入", "PrivateRecovery"),
        ("把脉养生记录", "PulseWellness"),
        ("把脉传统记录", "PulseTraditional")
    ]

    /// 临时目录中本 App 生成的已知产物前缀/扩展名。
    /// 只认这些，临时目录里其它文件一律不碰。
    private static let temporaryPrefixes = [
        "HealthReport-", "TCMPulse-", "PulseReport-", "PulseAssessment-",
        "PulseArchive-", "HealthIntelligence-Backup-", "update-download-"
    ]

    private static func isTemporaryArtifact(_ fileName: String) -> Bool {
        if fileName.hasSuffix(".ipa") { return true }
        return temporaryPrefixes.contains { fileName.hasPrefix($0) }
    }

    private static func directorySize(_ url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  let size = values.fileSize else { continue }
            total += Int64(size)
        }
        return total
    }

    private static func temporaryArtifactURLs() -> [URL] {
        let directory = FileManager.default.temporaryDirectory
        guard let names = try? FileManager.default.contentsOfDirectory(
            atPath: directory.path) else { return [] }
        return names
            .filter(isTemporaryArtifact)
            .map { directory.appendingPathComponent($0) }
    }

    /// 盘点当前占用。目录不存在按 0 计并仍列出（让用户知道
    /// 这类数据存在哪），临时产物合并为一行。
    static func scan() -> StorageSummary {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first
        var entries: [StorageEntry] = userDataDirectories.map { item in
            let size = support.map {
                directorySize($0.appendingPathComponent(item.folder, isDirectory: true))
            } ?? 0
            return StorageEntry(name: item.name, byteCount: size, kind: .userData)
        }
        let temporaryBytes = temporaryArtifactURLs().reduce(Int64(0)) { sum, url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            return sum + Int64(size)
        }
        entries.append(StorageEntry(
            name: "临时文件（导出与下载）",
            byteCount: temporaryBytes, kind: .temporaryArtifact))
        return StorageSummary(entries: entries)
    }

    struct CleanupResult: Equatable {
        let freedBytes: Int64
        let removedCount: Int
        let failedCount: Int
    }

    /// 只删已知临时产物；用户数据目录不在删除范围内。
    /// 单个失败不中断其余，失败数如实返回。
    static func cleanTemporaryArtifacts() -> CleanupResult {
        var freed: Int64 = 0
        var removed = 0
        var failed = 0
        for url in temporaryArtifactURLs() {
            let size = Int64(
                (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            do {
                try FileManager.default.removeItem(at: url)
                freed += size
                removed += 1
            } catch {
                failed += 1
            }
        }
        return CleanupResult(freedBytes: freed, removedCount: removed,
                             failedCount: failed)
    }
}
