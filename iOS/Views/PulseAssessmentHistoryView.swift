import SwiftUI
import UIKit
import CoreText
import HealthCore

struct PulseAssessmentHistoryView: View {
    @State private var records: [PulseAssessmentSnapshot] = []
    @State private var error: String?
    @State private var pendingDelete: UUID?

    private func rateText(_ snapshot: PulseAssessmentSnapshot) -> String {
        guard let rate = snapshot.rate else { return snapshot.outcomeLabel }
        return String(format: "%.0f 次/分", rate)
    }
    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.secondary) }
            if records.isEmpty && error == nil {
                ContentUnavailableView("暂无已保存的身体报告", systemImage: "doc.text",
                    description: Text("测量后在身体状态报告中主动保存。"))
            }
            ForEach(records) { snapshot in
                NavigationLink {
                    PulseAssessmentSnapshotView(snapshot: snapshot)
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(snapshot.measuredAt.formatted()).font(.headline)
                        Text(rateText(snapshot))
                        Text(snapshot.precision ? "精准三轮 · 已保存快照" : "快速测量 · 已保存快照").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .swipeActions { Button("删除", role: .destructive) { pendingDelete = snapshot.id } }
            }
            Section("保存说明") {
                Text("报告是独立副本，不刷新旧值。删除原始档案不会删除报告副本，可在本页单独删除。已分享的外部文件不受影响。").font(.footnote)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("身体报告历史")
        .onAppear { reload() }
        .refreshable { reload() }
        .confirmationDialog("删除这份本地报告？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }
                pendingDelete = nil
                do { try PulseAssessmentSnapshotStore.delete(id); reload() }
                catch { self.error = "删除失败，原档案未覆盖。" }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
    @MainActor private func reload() {
        do { records = try PulseAssessmentSnapshotStore.load().records.sorted { $0.measuredAt > $1.measuredAt }; self.error = nil }
        catch { records = []; self.error = "报告读取失败，不覆盖原文件。" }
    }
}

struct PulseAssessmentSnapshotView: View {
    let snapshot: PulseAssessmentSnapshot
    var body: some View {
        List {
            Section("已保存快照") {
                Text(snapshot.outcomeLabel).font(.headline)
                if let rate = snapshot.rate {
                    Text(rate.formatted(.number.precision(.fractionLength(0...1))) + " 次/分").font(.largeTitle.bold()).monospacedDigit()
                }
                LabeledContent("观测时间", value: snapshot.measuredAt.formatted())
                LabeledContent("保存时间", value: snapshot.savedAt.formatted())
            }
            Section("原始报告") { Text(snapshot.text).textSelection(.enabled) }
            Section("主动分享") {
                ShareLink(item: snapshot.text) { Label("分享文字报告", systemImage: "square.and.arrow.up") }
                PulseAssessmentPDFControls(text: snapshot.text)
                Text("历史快照不重新读取健康数据，不是医学诊断。").font(.footnote)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("身体状态报告")
    }
}
struct PulseAssessmentPDFControls: View {
    let text: String
    @State private var url: URL?
    @State private var error: String?
    var body: some View {
        if let url {
            ShareLink(item: url) { Label("分享 PDF", systemImage: "doc.richtext") }
            Button("删除临时 PDF", role: .destructive) {
                do { try FileManager.default.removeItem(at: url); self.url = nil; self.error = nil }
                catch { self.error = "临时文件删除失败。" }
            }
        } else {
            Button { generate() } label: { Label("生成 PDF", systemImage: "doc.text") }
        }
        if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
    }
    private func generate() {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let attributed = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black])
        let setter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let path = CGPath(rect: CGRect(x: 42, y: 42, width: 511, height: 758), transform: nil)
        var offset = 0
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            while offset < attributed.length {
                context.beginPage()
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: offset, length: 0), path, nil)
                let range = CTFrameGetVisibleStringRange(frame)
                guard range.length > 0 else { break }
                let cg = context.cgContext
                cg.saveGState(); cg.textMatrix = .identity
                cg.translateBy(x: 0, y: page.height); cg.scaleBy(x: 1, y: -1)
                CTFrameDraw(frame, cg); cg.restoreGState()
                offset += range.length
            }
        }
        guard offset == attributed.length, offset > 0 else { self.error = "分页未完成，未保存不完整 PDF。"; return }
        do {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("PulseAssessment-\(UUID().uuidString).pdf")
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            url = file; self.error = nil
        } catch { self.error = "PDF 生成失败，可分享文字报告。" }
    }
}
