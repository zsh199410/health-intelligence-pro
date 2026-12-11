import SwiftUI
import UIKit
import HealthCore

struct PulseReportView: View {
    let entry: PulseArchive.Entry
    @State private var pdfURL: URL?
    @State private var exportError: String?
    private var report: PulseReportContent { PulseReportContent(entry: entry) }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("光学脉率", systemImage: "heart.fill").foregroundStyle(.red).font(.subheadline.weight(.semibold))
                    Text("\(entry.optical.rate.formatted(.number.precision(.fractionLength(0...1)))) 次/分")
                        .font(.largeTitle.weight(.semibold)).monospacedDigit()
                    Text(entry.optical.start.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption).foregroundStyle(.secondary)
                    Label(entry.session == nil ? "独立光学记录" : "联合流程档案", systemImage: "info.circle")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let trace = entry.trace {
                Section("实际光学波形") { PulseStoredTraceView(trace: trace) }
            }
            ForEach(Array(report.sections.enumerated()), id: \.offset) { _, section in
                Section(section.title) {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled)
                    }
                }
            }
            Section("导出 · 包含个人健康数据") {
                ShareLink(item: report.text) { Label("分享文本报告", systemImage: "square.and.arrow.up") }
                if let pdfURL {
                    ShareLink(item: pdfURL) { Label("分享 PDF", systemImage: "doc.richtext") }
                } else {
                    Button("生成 PDF") { makePDF() }
                }
                if let exportError { Text(exportError).font(.footnote).foregroundStyle(.secondary) }
                Text("仅在主动导出时分享，报告不会自动上传。").font(.footnote)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("综合报告")
    }

    private func makePDF() {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PulseReport-\(UUID().uuidString).pdf")
        do {
            let data = renderer.pdfData { context in
                context.beginPage()
                var y: CGFloat = 42
                func draw(_ line: String, font: UIFont) {
                    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor.black]
                    let value = line as NSString
                    let size = value.boundingRect(with: CGSize(width: 511, height: CGFloat.greatestFiniteMagnitude),
                                                  options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                    let h = ceil(size.height) + 6
                    if y + h > 800 { context.beginPage(); y = 42 }
                    value.draw(with: CGRect(x: 42, y: y, width: 511, height: h),
                               options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                    y += h
                }
                draw(report.title, font: .boldSystemFont(ofSize: 22))
                for section in report.sections {
                    draw(section.title, font: .boldSystemFont(ofSize: 14))
                    for line in section.lines { draw(line, font: .systemFont(ofSize: 11)) }
                    y += 8
                }
            }
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            pdfURL = url; exportError = nil
        } catch { exportError = "PDF 生成失败，可分享文本报告。" }
    }
}
