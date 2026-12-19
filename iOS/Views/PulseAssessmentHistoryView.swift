import SwiftUI
import UIKit
import CoreText
import HealthCore
import UniformTypeIdentifiers

struct PulseAssessmentHistoryView: View {
    @State private var records: [PulseAssessmentSnapshot] = []
    @State private var error: String?
    @State private var pendingDelete: UUID?
    @State private var backupURL: URL?
    @State private var backupMessage: String?
    @State private var importingBackup = false
    @State private var pendingImport: (url: URL, preview: PulseBackupService.ImportPreview)?
    @EnvironmentObject private var journal: JournalStore

    private func inspectionText(_ inspection: PulseBackup.Inspection,
                                byteCount: Int, checksum: String) -> String {
        var lines = ["导出于 \(inspection.exportedAt.formatted(date: .abbreviated, time: .shortened)) · 版本 \(inspection.version)"]
        lines.append("把脉档案 \(inspection.archiveEntryCount) 条 · 报告 \(inspection.snapshotCount) 份 · 问卷 \(inspection.constitutionRecordCount) 条")
        if let journalCount = inspection.journalEntryCount {
            lines.append("健康日志 \(journalCount) 条")
        } else {
            lines.append("健康日志：旧版备份未包含（不是 0 条）")
        }
        if let earliest = inspection.earliestRecordAt, let latest = inspection.latestRecordAt {
            lines.append("记录范围 \(earliest.formatted(date: .abbreviated, time: .omitted)) – \(latest.formatted(date: .abbreviated, time: .omitted))")
        }
        lines.append("文件 \(max(1, byteCount / 1024)) KB · 校验和 \(checksum)")
        if inspection.issues.isEmpty {
            lines.append("校验通过。恢复只补入缺失记录，同 ID 不覆盖。")
        } else {
            lines.append("校验未通过：" + inspection.issues.joined(separator: "；"))
        }
        return lines.joined(separator: "\n")
    }

    private func rateText(_ snapshot: PulseAssessmentSnapshot) -> String {
        guard let rate = snapshot.rate else { return snapshot.outcomeLabel }
        return String(format: "%.0f 次/分", rate)
    }
    var body: some View {
        List {
            Section {
                NavigationLink("比较两份已保存报告") { PulseSnapshotComparisonView(records: records) }
                    .accessibilityIdentifier("pulse-report-compare")
            }
            Section("本地备份") {
                Button("导出备份（档案+报告+问卷+日志）") {
                    do {
                        let result = try PulseBackupService.exportWithInspection()
                        backupURL = result.url
                        backupMessage = inspectionText(result.inspection,
                                                       byteCount: result.byteCount,
                                                       checksum: result.checksum)
                    } catch { backupMessage = "备份导出失败，原数据不变。" }
                }
                .accessibilityIdentifier("pulse-backup-export")
                if let backupURL {
                    ShareLink(item: backupURL) { Label("分享备份文件", systemImage: "square.and.arrow.up") }
                }
                Button("从备份恢复") { importingBackup = true }
                    .accessibilityIdentifier("pulse-backup-import")
                if let backupMessage { Text(backupMessage).font(.footnote).foregroundStyle(.secondary) }
                Text("恢复先预检呈现内容与校验和，确认后才写入；只补入缺失记录，同 ID 不覆盖，校验失败或写入失败不改动原数据。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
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
                        if let tendency = snapshot.tendencyPrimary {
                            Text("把脉推测：" + tendency + "倾向").font(.subheadline).foregroundStyle(.teal)
                        }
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
        .fileImporter(isPresented: $importingBackup, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                do {
                    // 先只读预检，确认后才真正恢复。
                    pendingImport = (url, try PulseBackupService.inspectFile(url))
                } catch { backupMessage = "备份文件无法读取或格式不正确，原数据不变。" }
            case .failure:
                backupMessage = "未选择备份文件。"
            }
        }
        .confirmationDialog("确认从这份备份恢复？",
            isPresented: Binding(get: { pendingImport != nil },
                                 set: { if !$0 { pendingImport = nil } })) {
            if let pending = pendingImport, pending.preview.inspection.isValid {
                Button("确认恢复（只补缺失，不覆盖）") {
                    pendingImport = nil
                    do {
                        let counts = try PulseBackupService.importFile(pending.url)
                        backupMessage = "恢复完成：新增档案 \(counts.entriesAdded)、报告 \(counts.snapshotsAdded)、问卷 \(counts.constitutionRecordsAdded)、日志 \(counts.journalEntriesAdded)，跳过已有 \(counts.skipped)。"
                        journal.reloadFromDisk()
                        reload()
                    } catch { backupMessage = "恢复失败，原数据已回滚不变。" }
                }
            }
            Button("取消", role: .cancel) { pendingImport = nil }
        } message: {
            if let pending = pendingImport {
                Text(inspectionText(pending.preview.inspection,
                                    byteCount: pending.preview.byteCount,
                                    checksum: pending.preview.checksum))
            }
        }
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
        PulseScreen {
            PulsePanel("已保存快照", symbol: "doc.text") {
                Text(snapshot.outcomeLabel).font(.headline)
                if let rate = snapshot.rate {
                    Text(rate.formatted(.number.precision(.fractionLength(0...1))) + " 次/分").font(.largeTitle.bold()).monospacedDigit()
                }
                LabeledContent("观测时间", value: snapshot.measuredAt.formatted())
                LabeledContent("保存时间", value: snapshot.savedAt.formatted())
            }
            if let constitution = snapshot.verifiedConstitution {
                PulsePanel("保存时的体质问卷", symbol: "leaf") { ConstitutionResultCard(record: constitution) }
            }
            if let traces = snapshot.traces {
                ForEach(Array(traces.enumerated()), id: \.offset) { index, trace in
                    if let trace {
                        PulsePanel("第 \(index + 1) 轮原始波形", symbol: "doc.text") {
                            PulseStoredTraceView(trace: trace, referenceRate: snapshot.rounds[index].rate)
                        }
                    }
                }
            }
            PulsePanel("原始报告", symbol: "doc.text") {
                if let notice = snapshot.constitutionHistoryNotice {
                    Label(notice, systemImage: "exclamationmark.circle")
                        .font(.footnote).foregroundStyle(.secondary)
                        .accessibilityIdentifier("pulse-history-unverified-constitution")
                }
                Text(snapshot.text).textSelection(.enabled)
            }
            PulsePanel("主动分享", symbol: "doc.text") {
                ShareLink(item: snapshot.exportText) { Label("分享文字报告", systemImage: "square.and.arrow.up") }
                PulseAssessmentPDFControls(text: snapshot.exportText, rounds: snapshot.rounds, traces: snapshot.traces, constitution: snapshot.verifiedConstitution)
                Text("历史快照不重新读取健康数据，不是医学诊断。").font(.footnote)
            }
        }
        .navigationTitle("身体状态报告")
    }
}
struct PulseAssessmentPDFControls: View {
    let text: String
    let rounds: [PulseMeasurementSession.Optical]
    let traces: [PulseArchive.Trace?]?
    let constitution: ConstitutionStandardScore.Record?
    let tendency: PulseConstitutionTendency.Result?
    init(text: String, rounds: [PulseMeasurementSession.Optical] = [], traces: [PulseArchive.Trace?]? = nil, constitution: ConstitutionStandardScore.Record? = nil, tendency: PulseConstitutionTendency.Result? = nil) {
        self.text = text; self.rounds = rounds; self.traces = traces; self.constitution = constitution; self.tendency = tendency
    }
    @State private var imageURL: URL?
    @State private var url: URL?
    @State private var error: String?
    var body: some View {
        if let url {
            ShareLink(item: url) { Label("分享 PDF", systemImage: "doc.richtext") }
            if let imageURL {
                ShareLink(item: imageURL) { Label("分享高清长图", systemImage: "photo") }
                Button("删除临时长图", role: .destructive) {
                    do { try FileManager.default.removeItem(at: imageURL); self.imageURL = nil; self.error = nil }
                    catch { self.error = "临时长图删除失败。" }
                }
            } else {
                Button("生成高清长图") { generateImage(from: url) }
            }
            Button("删除临时 PDF", role: .destructive) {
                do {
                    if let imageURL { try FileManager.default.removeItem(at: imageURL); self.imageURL = nil }
                    try FileManager.default.removeItem(at: url); self.url = nil; self.error = nil
                }
                catch { self.error = "临时文件删除失败。" }
            }
        } else {
            Button { generate() } label: { Label("生成 PDF", systemImage: "doc.text") }
        }
        if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
    }
    private func generateImage(from url: URL) {
        guard let document = CGPDFDocument(url as CFURL), (1...8).contains(document.numberOfPages) else {
            error = "长图最多支持 8 页，请使用完整 PDF 分享较长报告。"; return
        }
        let size = CGSize(width: 595, height: CGFloat(842 * document.numberOfPages))
        let format = UIGraphicsImageRendererFormat(); format.scale = 2; format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            UIColor.white.setFill(); renderer.cgContext.fill(CGRect(origin: .zero, size: size))
            for index in 1...document.numberOfPages {
                guard let page = document.page(at: index) else { continue }
                let cg = renderer.cgContext
                cg.saveGState()
                cg.translateBy(x: 0, y: CGFloat(842 * index)); cg.scaleBy(x: 1, y: -1)
                cg.concatenate(page.getDrawingTransform(.mediaBox, rect: CGRect(x: 0, y: 0, width: 595, height: 842), rotate: 0, preserveAspectRatio: true))
                cg.drawPDFPage(page); cg.restoreGState()
            }
        }
        guard let data = image.pngData() else { error = "长图生成失败，可分享 PDF。"; return }
        do {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("PulseAssessment-\(UUID().uuidString).png")
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            imageURL = file; error = nil
        } catch { self.error = "长图保存失败，可分享 PDF。" }
    }
    private func drawTendency(_ result: PulseConstitutionTendency.Result, in cg: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 16), .foregroundColor: UIColor.black]
        ("把脉体质倾向 · 直接推测" as NSString).draw(in: CGRect(x: 42, y: 42, width: 511, height: 28), withAttributes: title)
        (("本次把脉推测：" + result.primary.name + "倾向") as NSString)
            .draw(in: CGRect(x: 42, y: 78, width: 511, height: 28), withAttributes: attrs)
        for (index, item) in result.scores.enumerated() {
            let y = CGFloat(130 + index * 52)
            (item.name as NSString).draw(at: CGPoint(x: 42, y: y), withAttributes: attrs)
            cg.setFillColor(UIColor.systemTeal.cgColor)
            cg.fill(CGRect(x: 115, y: y, width: CGFloat(item.score / 100) * 285, height: 18))
            (String(format: "%.0f", item.score) as NSString)
                .draw(at: CGPoint(x: 412, y: y), withAttributes: attrs)
        }
        let footer = (result.primary.reasons.isEmpty ? "" : "主要依据：" + result.primary.reasons.joined(separator: "；") + "\n")
            + result.confidenceText + "\n实测倾向推测，非国标问卷判定、非疾病诊断。"
        (footer as NSString).draw(in: CGRect(x: 42, y: 620, width: 511, height: 140), withAttributes: attrs)
    }
    private func drawConstitution(_ record: ConstitutionStandardScore.Record, in cg: CGContext) {
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        ("九类体质转化分 · 本人问卷" as NSString).draw(in: CGRect(x: 42, y: 42, width: 511, height: 28), withAttributes: attrs)
        ((record.date.formatted() + " · " + record.version) as NSString).draw(in: CGRect(x: 42, y: 78, width: 511, height: 48), withAttributes: attrs)
        for (index, row) in record.results.enumerated() {
            let y = CGFloat(145 + index * 58)
            (row.table.label as NSString).draw(at: CGPoint(x: 42, y: y), withAttributes: attrs)
            cg.setFillColor(UIColor.systemTeal.cgColor)
            cg.fill(CGRect(x: 115, y: y, width: CGFloat(row.score / 100) * 285, height: 18))
            ((row.score.formatted(.number.precision(.fractionLength(1))) + " · " + row.outcome.rawValue) as NSString)
                .draw(at: CGPoint(x: 412, y: y), withAttributes: attrs)
        }
        ("转化分 0–100；不是患病概率。平和质与偏颇质判定条件不同。兼夹与倾向全部保留，详见正文。调养建议为一般生活方式教育。" as NSString)
            .draw(in: CGRect(x: 42, y: 710, width: 511, height: 80), withAttributes: attrs)
    }
    private func drawTrace(_ trace: PulseArchive.Trace, round: PulseMeasurementSession.Optical,
                           index: Int, in cg: CGContext) {
        let title = "第 \(index + 1) 轮 · 原始 \(trace.channel) 通道"
        let detail = "\(round.start.formatted()) – \(round.end.formatted())\n\(trace.points.count) 点 · \(trace.segments.count) 段；断点不连接，无插值。"
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.black]
        (title as NSString).draw(in: CGRect(x: 42, y: 42, width: 511, height: 30), withAttributes: attrs)
        (detail as NSString).draw(in: CGRect(x: 42, y: 76, width: 511, height: 65), withAttributes: attrs)
        let rect = CGRect(x: 70, y: 165, width: 470, height: 460)
        let minimum = trace.points.map(\.intensity).min() ?? 0
        let maximum = trace.points.map(\.intensity).max() ?? 1
        let span = max(0.000001, maximum - minimum)
        let duration = trace.points.last?.seconds ?? 1
        cg.saveGState()
        cg.setStrokeColor(UIColor.black.cgColor); cg.setLineWidth(0.5)
        cg.stroke(rect)
        cg.setStrokeColor(UIColor.systemRed.cgColor); cg.setLineWidth(0.6)
        for segment in trace.segments {
            cg.beginPath()
            for (i, point) in segment.enumerated() {
                let position = CGPoint(x: rect.minX + CGFloat(point.seconds / duration) * rect.width,
                    y: rect.maxY - CGFloat((point.intensity - minimum) / span) * rect.height)
                if i == 0 { cg.move(to: position) } else { cg.addLine(to: position) }
                if segment.count == 1 { cg.fillEllipse(in: CGRect(x: position.x - 1, y: position.y - 1, width: 2, height: 2)) }
            }
            cg.strokePath()
        }
        cg.restoreGState()
        let axis = "时间：0 – \(duration.formatted(.number.precision(.fractionLength(3)))) s\n归一化相机亮度：\(minimum.formatted(.number.precision(.fractionLength(5)))) – \(maximum.formatted(.number.precision(.fractionLength(5))))\n仅表示原始光学亮度，不是 ECG、血压或传统脉力。"
        (axis as NSString).draw(in: CGRect(x: 42, y: 650, width: 511, height: 100), withAttributes: attrs)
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
            if offset == attributed.length, let tendency {
                context.beginPage(); drawTendency(tendency, in: context.cgContext)
            }
            if offset == attributed.length, let constitution,
               ConstitutionStandardScore.verified(constitution, through: Date()) != nil {
                context.beginPage(); drawConstitution(constitution, in: context.cgContext)
            }
            if offset == attributed.length, let traces, traces.count == rounds.count {
                for (index, trace) in traces.enumerated() {
                    guard let trace, PulseArchive.Trace(channel: trace.channel, points: trace.points) != nil,
                          trace.channel == rounds[index].channel,
                          let end = trace.points.last?.seconds,
                          abs(end - rounds[index].end.timeIntervalSince(rounds[index].start)) <= 0.01 else { continue }
                    context.beginPage()
                    drawTrace(trace, round: rounds[index], index: index, in: context.cgContext)
                }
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
