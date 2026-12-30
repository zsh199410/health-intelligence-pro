import Foundation
import Combine
import HealthCore

@MainActor
final class JournalStore: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    @Published var errorMessage: String?

    private var fileURL: URL { Self.fileURL }

    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PrivateJournal", isDirectory: true)
            .appendingPathComponent("entries.json")
    }

    /// 备份导出/恢复用：文件不存在返回空数组；损坏则抛错，不静默当空。
    static func loadEntries() throws -> [JournalEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try JSONDecoder().decode([JournalEntry].self, from: Data(contentsOf: fileURL))
    }

    static func replaceEntries(_ entries: [JournalEntry]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(entries)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    /// 备份恢复后刷新内存列表。
    func reloadFromDisk() {
        do { entries = try Self.loadEntries() }
        catch { errorMessage = "本地健康笔记读取失败：\(error.localizedDescription)" }
    }

    init() { load() }

    func add(category: JournalEntry.Category, title: String, detail: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        entries.insert(JournalEntry(category: category, title: trimmed, detail: detail), at: 0)
        persist()
    }

    func removeAll() {
        entries = []
        persist()
    }

    /// 按 ID 删除：筛选/搜索后下标与原数组不一致，必须走 ID。
    func remove(id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    func remove(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) { entries.remove(at: index) }
        persist()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do { entries = try JSONDecoder().decode([JournalEntry].self, from: Data(contentsOf: fileURL)) }
        catch { errorMessage = "本地健康笔记读取失败：\(error.localizedDescription)" }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(entries)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
        } catch { errorMessage = "健康笔记保存失败：\(error.localizedDescription)" }
    }
}
