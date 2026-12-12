import SwiftUI
import UIKit
import HealthCore

struct PulseReportView: View {
    let entry: PulseArchive.Entry
    @State private var pdfURL: URL?
    @State private var exportError: String?
    private var report: PulseReportContent { PulseReportContent(entry: entry) }

    var body: some View {
        PulseScreen {
            PulsePanel("本次实际光学记录", symbol: "heart.fill") {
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
            if let features = entry.signalFeatures {
                PulsePanel("脉搏信号特征", symbol: "doc.text") {
                    PulseSignalFeaturesView(features: features, duration: entry.optical.end.timeIntervalSince(entry.optical.start))
                }
            }
            if let trace = entry.trace {
                PulsePanel("实际光学波形", symbol: "doc.text") { PulseStoredTraceView(trace: trace, referenceRate: entry.optical.rate) }
            }
            ForEach(Array(report.sections.enumerated()), id: \.offset) { _, section in
                PulsePanel(section.title, symbol: "doc.text") {
                    ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled)
                    }
                }
            }
            PulsePanel("导出 · 包含个人健康数据", symbol: "doc.text") {
                ShareLink(item: report.text) { Label("分享文本报告", systemImage: "square.and.arrow.up") }
                if let trace = entry.trace {
                    ShareLink(item: traceCSV(trace)) { Label("分享原始光学采样 CSV 文本", systemImage: "tablecells") }
                }
                if let pdfURL {
                    ShareLink(item: pdfURL) { Label("分享 PDF", systemImage: "doc.richtext") }
                } else {
                    Button("生成 PDF") { makePDF() }
                }
                if let exportError { Text(exportError).font(.footnote).foregroundStyle(.secondary) }
                Text("仅在主动导出时分享，报告不会自动上传。").font(.footnote)
            }
        }
        .navigationTitle("综合报告")
    }

    private func traceCSV(_ trace: PulseArchive.Trace) -> String {
        let header = "seconds,intensity,channel"
        let rows = trace.points.map {
            String(format: "%.6f,%.8f,%@", locale: Locale(identifier: "en_US_POSIX"), $0.seconds, $0.intensity, trace.channel)
        }
        return ([header] + rows).joined(separator: "\n")
    }

    private func drawTrace(_ trace: PulseArchive.Trace, context: UIGraphicsPDFRendererContext) {
        let plot = CGRect(x: 54, y: 110, width: 487, height: 260)
        let cg = context.cgContext
        let duration = trace.points.last?.seconds ?? 0
        guard duration > 0, let minimum = trace.points.map(\.intensity).min(),
              let maximum = trace.points.map(\.intensity).max() else { return }
        let lo = minimum, hi = max(maximum, minimum + 0.000001)
        let titleAttributes: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18), .foregroundColor: UIColor.black]
        ("实际光学亮度序列" as NSString).draw(at: CGPoint(x: 42, y: 42), withAttributes: titleAttributes)
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.darkGray]
        ("\(trace.channel) 通道 · \(trace.points.count) 个采样点 · 相对亮度（非 ECG）" as NSString).draw(at: CGPoint(x: 42, y: 72), withAttributes: attributes)
        cg.setStrokeColor(UIColor.lightGray.cgColor); cg.setLineWidth(0.6)
        cg.stroke(plot)
        cg.saveGState(); cg.clip(to: plot)
        cg.setStrokeColor(UIColor.systemRed.cgColor); cg.setFillColor(UIColor.systemRed.cgColor); cg.setLineWidth(0.8)
        func position(_ point: PulseArchive.Trace.Point) -> CGPoint {
            CGPoint(x: plot.minX + CGFloat(point.seconds / duration) * plot.width,
                    y: plot.maxY - CGFloat((point.intensity - lo) / (hi - lo)) * plot.height)
        }
        for segment in trace.segments {
            guard let first = segment.first else { continue }
            if segment.count == 1 {
                let p = position(first)
                cg.fillEllipse(in: CGRect(x: p.x - 1.5, y: p.y - 1.5, width: 3, height: 3))
            } else {
                cg.beginPath(); cg.move(to: position(first))
                for point in segment.dropFirst() { cg.addLine(to: position(point)) }
                cg.strokePath()
            }
        }
        cg.restoreGState()
        ("0 秒" as NSString).draw(at: CGPoint(x: plot.minX, y: plot.maxY + 9), withAttributes: attributes)
        ("\(duration.formatted(.number.precision(.fractionLength(2)))) 秒" as NSString).draw(at: CGPoint(x: plot.maxX - 75, y: plot.maxY + 9), withAttributes: attributes)
        ("相对亮度范围：\(minimum.formatted(.number.precision(.fractionLength(5)))) – \(maximum.formatted(.number.precision(.fractionLength(5))))" as NSString)
            .draw(at: CGPoint(x: 42, y: 405), withAttributes: attributes)
        ("仅连接连续实测点，保留时间断点；不能用于判断心律、脏腑或体质。" as NSString)
            .draw(at: CGPoint(x: 42, y: 427), withAttributes: attributes)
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
                if let trace = entry.trace {
                    context.beginPage()
                    drawTrace(trace, context: context)
                }
            }
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            pdfURL = url; exportError = nil
        } catch { exportError = "PDF 生成失败，可分享文本报告。" }
    }
}
