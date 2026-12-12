import SwiftUI
import UIKit
import CoreText
import HealthCore

struct PulseTCMReportView: View {
    let record: PulseTraditionalRecord.FourExam
    let optical: PulseArchive.Entry?
    let palpation: PulseTraditionalRecord.Palpation?
    let constitution: ConstitutionStandardScore.Record?
    @State private var pdf: URL?
    @State private var error: String?
    private var report: PulseTCMReportContent {
        .init(record: record, optical: optical, palpation: palpation, constitution: constitution)
    }
    var body: some View {
        List {
            ForEach(Array(report.sections.enumerated()), id: \.offset) { _, section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled)
                    }
                }
            }
            if let optical, optical.id == record.opticalRecordID, let trace = optical.trace {
                Section("实际光学曲线 · App 内回看") { PulseStoredTraceView(trace: trace) }
            }
            Section("主动导出") {
                ShareLink(item: report.text) { Label("分享完整文字报告", systemImage: "square.and.arrow.up") }
                if let pdf {
                    ShareLink(item: pdf) { Label("分享 PDF 资料报告", systemImage: "doc.richtext") }
                    Button("删除临时 PDF", role: .destructive) {
                        do { try FileManager.default.removeItem(at: pdf); self.pdf = nil }
                        catch { self.error = "临时文件删除失败。" }
                    }
                } else {
                    Button("生成 PDF 资料报告") { generatePDF() }
                }
                if let error { Text(error).foregroundStyle(.secondary).font(.caption) }
                Text("包含个人健康资料；仅主动分享。PDF 为完整文字资料，原始曲线另见光学报告。").font(.footnote)
            }
        }
        .navigationTitle("中医脉诊报告")
        .listStyle(.insetGrouped)
    }
    private func generatePDF() {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let font = UIFont.systemFont(ofSize: 11)
        let attributed = NSMutableAttributedString(string: report.title + "\n\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 20), .foregroundColor: UIColor.black])
        for section in report.sections {
            attributed.append(NSAttributedString(string: section.title + "\n", attributes: [.font: UIFont.boldSystemFont(ofSize: 14), .foregroundColor: UIColor.black]))
            attributed.append(NSAttributedString(string: section.lines.joined(separator: "\n") + "\n\n", attributes: [.font: font, .foregroundColor: UIColor.black]))
        }
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let path = CGPath(rect: CGRect(x: 42, y: 42, width: 511, height: 758), transform: nil)
        var offset = 0
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            while offset < attributed.length {
                context.beginPage()
                let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: offset, length: 0), path, nil)
                let visible = CTFrameGetVisibleStringRange(frame)
                guard visible.length > 0 else { break }
                let cg = context.cgContext
                cg.saveGState()
                cg.textMatrix = .identity
                cg.translateBy(x: 0, y: page.height)
                cg.scaleBy(x: 1, y: -1)
                CTFrameDraw(frame, cg)
                cg.restoreGState()
                offset += visible.length
            }
        }
        guard offset == attributed.length else { self.error = "PDF 分页未完成，未保存不完整文件。"; return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TCMPulse-\(UUID().uuidString).pdf")
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            pdf = url; self.error = nil
        } catch { self.error = "PDF 保存失败，可分享文字报告。" }
    }
}
