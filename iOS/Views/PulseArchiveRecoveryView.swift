import SwiftUI
import HealthCore

/// Recovery candidates are intentionally separate files. The user's original
/// archive is never replaced by this screen, including on failure.
struct PulseArchiveRecoveryView: View {
    @State private var source: Data?
    @State private var preview: PulseArchiveRecovery.Preview?
    @State private var originalURL: URL?
    @State private var candidateURL: URL?
    @State private var status: String?
    var body: some View {
        List {
            Section("原始档案保护") {
                Text("只读检查本地原文件，按完整记录核验。不会自动修复、删除或覆盖原档案。")
                Button("检查原始档案") { inspect() }
                if let status { Text(status).font(.footnote).foregroundStyle(.secondary) }
            }
            if let preview {
                Section("恢复检查结果") {
                    LabeledContent("完整记录", value: "\(preview.recoveredEntries) / \(preview.totalEntries)")
                    LabeledContent("完整精准组", value: "\(preview.recoveredGroups) / \(preview.totalGroups)")
                    LabeledContent("未纳入记录", value: "\(preview.totalEntries - preview.recoveredEntries)")
                    Text("损坏、重复或关联不完整的记录不会纳入恢复候选。原文件仍保留全部原始字节。").font(.footnote)
                    Button("准备恢复候选副本") {
                        do {
                            guard candidateURL == nil else { return }
                            candidateURL = try PulseLocalArchive.recoveryExport(JSONEncoder().encode(preview.candidate), candidate: true)
                        } catch { status = "候选副本创建失败。" }
                    }.disabled(candidateURL != nil)
                }
            }
            if source != nil {
                Section("主动导出 · 含私人健康数据") {
                    Button("准备原始档案副本") {
                        do {
                            guard let source, originalURL == nil else { return }
                            originalURL = try PulseLocalArchive.recoveryExport(source, candidate: false)
                        } catch { status = "原始副本创建失败。" }
                    }.disabled(originalURL != nil)
                    if let originalURL {
                        ShareLink(item: originalURL) { Label("分享原始档案副本", systemImage: "square.and.arrow.up") }
                    }
                    if let candidateURL {
                        ShareLink(item: candidateURL) { Label("分享恢复候选 JSON", systemImage: "square.and.arrow.up") }
                    }
                    if originalURL != nil || candidateURL != nil {
                        Button("删除临时导出副本", role: .destructive) { removeCopies() }
                    }
                    Text("请只保存到自己信任的位置。App 不会自动上传。导出的候选需要另行核对；此页不将候选写回档案。").font(.footnote)
                }
            }
        }
        .navigationTitle("档案恢复检查")
        .listStyle(.insetGrouped)
    }
    private func inspect() {
        guard removeCopies() else { return }
        preview = nil; source = nil; status = nil
        do {
            let data = try PulseLocalArchive.recoverySource()
            source = data
            do {
                preview = try PulseArchiveRecovery.preview(data)
                status = "只读检查完成，原档案未修改。"
            } catch { status = "没有可安全生成的恢复候选；仍可主动导出原始文件供核查。" }
        } catch { status = "无法读取原文件，请确认设备已解锁后重试。" }
    }
    @discardableResult private func removeCopies() -> Bool {
        do {
            if let originalURL {
                try FileManager.default.removeItem(at: originalURL); self.originalURL = nil
            }
            if let candidateURL {
                try FileManager.default.removeItem(at: candidateURL); self.candidateURL = nil
            }
            return true
        } catch { status = "临时副本删除失败，未修改原始档案。"; return false }
    }
}
