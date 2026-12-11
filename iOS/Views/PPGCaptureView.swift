import SwiftUI
import UIKit
import Charts
import HealthCore

struct PPGCaptureView: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    private let onBegin: (() -> Void)?
    private let onRejected: (() -> Void)?
    private let onAccept: ((PulseMeasurementSession.Optical) -> Bool)?
    @State private var handoffError = false
    @State private var handoffPending = false
    @State private var archiveStatus: String?

    init(onBegin: (() -> Void)? = nil, onRejected: (() -> Void)? = nil,
         onAccept: ((PulseMeasurementSession.Optical) -> Bool)? = nil) {
        self.onBegin = onBegin; self.onRejected = onRejected; self.onAccept = onAccept
    }
    @StateObject private var capture = PPGCameraCapture()
    @State private var showingGuide = false
    @State private var uploadStatus: String?

    private var state: PPGCameraCapture.Snapshot { capture.snapshot }
    private var timeStyle: Date.FormatStyle {
        .dateTime.year().month().day().hour().minute().second().locale(Locale(identifier: "zh_CN"))
    }


    /// Desensitized one-tap report so results can be pasted back without
    /// screen recording. Contains no health values beyond the experimental
    /// estimate already shown on this page.
    private var reportText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        var lines = ["智能把脉诊断报告 v\(version) (\(build))",
                     "时间：\(Date().formatted(date: .abbreviated, time: .standard))",
                     "结果：\(state.message)"]
        if let estimate = state.estimate {
            lines.append("实验脉率：\(estimate.beatsPerMinute.formatted(.number.precision(.fractionLength(0)))) 次/分")
        }
        if let code = state.rejectCode { lines.append("原因码：\(code)") }
        if let d = state.diagnostics {
            lines.append("覆盖：\(d.contactFraction.formatted(.percent.precision(.fractionLength(0))))")
            lines.append("红/绿/蓝均值：\(d.meanRed.formatted(.number.precision(.fractionLength(2)))) / \(d.meanGreen.formatted(.number.precision(.fractionLength(2)))) / \(d.meanBlue.formatted(.number.precision(.fractionLength(2))))")
            lines.append("饱和：\(d.meanClippedFraction.formatted(.percent.precision(.fractionLength(1))))")
            lines.append("采样：\(d.frameCount) 帧 · \(d.framesPerSecond.formatted(.number.precision(.fractionLength(0)))) 帧/秒 · 时长 \(d.duration.formatted(.number.precision(.fractionLength(1)))) 秒")
        }
        if let torch = state.torchLevel {
            lines.append("补光档位：\(torch.formatted(.number.precision(.fractionLength(2))))")
        }
        if let channel = state.channel { lines.append("分析通道：\(channel)") }
        if let peaks = state.peakCount { lines.append("检出峰数：\(peaks)") }
        if let cv = state.intervalCV {
            lines.append("峰间距变异系数：\(cv.formatted(.percent.precision(.fractionLength(1))))")
        }
        if let first = state.waveform.first {
            lines.append("帧序列（相对毫秒,红×1000,绿×1000,蓝×1000,饱和×1000,接触1/0）：")
            for frame in state.waveform {
                let ms = Int(((frame.timestamp - first.timestamp) * 1000).rounded())
                lines.append("\(ms),\(Int((frame.redLevel * 1000).rounded())),\(Int((frame.greenLevel * 1000).rounded())),\(Int((frame.blueLevel * 1000).rounded())),\(Int((frame.clippedFraction * 1000).rounded())),\(frame.contact ? 1 : 0)")
            }
        }
        return lines.joined(separator: "\n")
    }


    /// Owner-requested automatic report upload to her own NAS receiver
    /// (ppg.vip668.xin). Desensitized diagnostics plus frame series only.
    private func uploadReport() {
        let text = reportText
        uploadStatus = "诊断报告上传中…"
        var request = URLRequest(url: URL(string: "https://ppg.vip668.xin/report")!)
        request.httpMethod = "POST"
        request.setValue("rlQ7G0YNnGVVSgZtbiQ7_wDe_JoWKcCR", forHTTPHeaderField: "X-Report-Key")
        request.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(text.utf8)
        URLSession.shared.dataTask(with: request) { _, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async {
                uploadStatus = ok ? "诊断报告已自动上传" : "诊断报告上传失败，可点复制手动发送"
            }
        }.resume()
    }

    var body: some View {
        Form {
            Section("智能把脉 · 相机 PPG 实验功能") {
                Text("两根手指：中指盖住闪光灯，食指指腹轻轻覆盖后置广角镜头，保持静止。放好位置震一下自动开始，采集约 12 秒自动结束。如有不适或发热，请立即停止。")
                statusContent
                if state.stage.isBusy {
                    Button("停止采集", role: .cancel) { capture.stop() }
                        .accessibilityIdentifier("ppg-stop")
                } else {
                    Button(state.stage == .idle ? "开始采集" : "重新测量") { archiveStatus = nil; handoffError = false; handoffPending = true; onBegin?(); capture.start() }
                        .accessibilityIdentifier(state.stage == .idle ? "ppg-start" : "ppg-retry")
                        .disabled(phase != .active)
                }
                if state.stage == .idle || state.stage == .failed || state.stage == .stopped {
                    PPGPhoneBackDiagramView(placement: .correct, showLabels: true)
                        .frame(maxWidth: .infinity)
                }
                Button("查看完整放置指南") { showingGuide = true }
                    .disabled(state.stage.isBusy)
                Button("放置示意图") { showingGuide = true }
                    .disabled(state.stage.isBusy)
                Text("画面仅在本机提取亮度变化，随后释放。手指移动、环境光和相机设置会影响读数。")
                    .font(.footnote)
            }

            if !state.waveform.isEmpty {
                Section(state.stage == .completed ? "本次完整指尖光学波形" : "实时指尖光学波形") {
                    PPGOpticalTracePlot(frames: state.waveform)
                    Text(state.stage == .completed
                         ? "本次采集的全部相机采样点，按实际帧时间绘制。"
                         : "最近约 4 秒的相机采样点；不代表质量已通过。")
                        .font(.footnote)
                }
            }

            if state.stage == .completed, let estimate = state.estimate,
               let shortest = estimate.intervals.min(), let longest = estimate.intervals.max(),
               let first = state.waveform.first, let last = state.waveform.last {
                Section("本次脉搏 · 实验估算") {
                    LabeledContent("光学脉率", value: "\(Int(estimate.beatsPerMinute.rounded())) 次/分")
                        .accessibilityIdentifier("ppg-pulse-result")
                    LabeledContent("有效光学峰间距", value: "\(estimate.intervals.count) 个")
                    LabeledContent("峰间距范围", value: "\(Int((shortest * 1000).rounded()))–\(Int((longest * 1000).rounded())) 毫秒")
                    LabeledContent("实际采样时长", value: "\((last.timestamp - first.timestamp).formatted(.number.precision(.fractionLength(1)))) 秒")
                    LabeledContent("来源", value: "本机后置广角相机 · PPG")
                    if let window = state.acquisitionWindow {
                        Text("采集时间：\(window.lowerBound.formatted(timeStyle)) – \(window.upperBound.formatted(timeStyle))")
                            .font(.footnote)
                    } else {
                        Text("绝对采集时间未能对齐；不进行时段匹配。")
                            .font(.footnote)
                    }
                    Text("通过实验初筛不代表医学验证或心律正常。峰间距取自光学脉搏波，不是 ECG R–R 间期。约 12 秒记录不报告可靠的 PRV/HRV 或压力评分。")
                        .font(.footnote)
                    Text("有效脉率保存至本地最近记录；原始波形在当前采集页展示。")
                        .font(.footnote)
                    if let onAccept {
                        if handoffPending {
                            Text("等待新一轮采集结果。").font(.footnote)
                        } else if let window = state.acquisitionWindow, let peaks = state.peakCount,
                           let cv = state.intervalCV, let channel = state.channel,
                           let coverage = state.diagnostics?.contactFraction {
                            Button("使用本次结果并返回") {
                                let optical = PulseMeasurementSession.Optical(
                                    rate: estimate.beatsPerMinute, start: window.lowerBound, end: window.upperBound,
                                    peakCount: peaks, coefficientOfVariation: cv, channel: channel, coverage: coverage)
                                if onAccept(optical) { dismiss() } else { handoffError = true }
                            }
                            .accessibilityIdentifier("ppg-use-session-result")
                        } else {
                            Text("采集时间或质量字段缺失，不能纳入本次完整流程，请重测。").font(.footnote)
                        }
                        if handoffError {
                            Text("本次结果未通过会话核验，请重新测量。").font(.footnote)
                        }
                    }
                }
            }

            if state.diagnostics != nil || state.stage == .failed || state.stage == .completed {
                Section("采集诊断 · 脱敏摘要") {
                    if let diagnostics = state.diagnostics {
                        LabeledContent("指尖覆盖", value: diagnostics.contactFraction.formatted(.percent.precision(.fractionLength(0))))
                        LabeledContent("红/绿/蓝均值", value: "\(diagnostics.meanRed.formatted(.number.precision(.fractionLength(2)))) / \(diagnostics.meanGreen.formatted(.number.precision(.fractionLength(2)))) / \(diagnostics.meanBlue.formatted(.number.precision(.fractionLength(2))))")
                        LabeledContent("饱和像素", value: diagnostics.meanClippedFraction.formatted(.percent.precision(.fractionLength(1))))
                        LabeledContent("采样", value: "\(diagnostics.frameCount) 帧 · \(diagnostics.framesPerSecond.formatted(.number.precision(.fractionLength(0)))) 帧/秒 · \(diagnostics.duration.formatted(.number.precision(.fractionLength(1)))) 秒")
                    }
                    if let torchLevel = state.torchLevel {
                        LabeledContent("补光档位", value: torchLevel.formatted(.number.precision(.fractionLength(2))))
                    }
                    if let channel = state.channel {
                        LabeledContent("分析通道", value: channel == "green" ? "绿" : channel == "blue" ? "蓝" : "红")
                    }
                    if let peakCount = state.peakCount {
                        LabeledContent("检出光学峰", value: "\(peakCount) 个")
                    }
                    if let intervalCV = state.intervalCV {
                        LabeledContent("峰间距变异系数", value: intervalCV.formatted(.percent.precision(.fractionLength(1))))
                    }
                    if let archiveStatus { Text(archiveStatus).font(.footnote) }
                    if let uploadStatus {
                        Text(uploadStatus).font(.footnote)
                    }
                    Button("复制诊断报告") {
                        UIPasteboard.general.string = reportText
                    }
                    ShareLink(item: reportText) {
                        Text("分享诊断报告")
                    }
                    if let rejectCode = state.rejectCode {
                        LabeledContent("拒测原因码", value: rejectCode)
                    }
                    Text("仅为通道统计与质量诊断，不含图像，不作健康结论。")
                        .font(.footnote)
                }
            }

            Section("信号质量与口径") {
                Text("采集结束后检查有效时长、帧时序与连续性、曝光、亮度变化、指尖覆盖及峰间距稳定性。任一门禁失败不生成脉率；没有结果不等于正常或异常。")
                Text("采集进度仅表示经过的时间，不是信号质量百分比。现有门槛为实验性，仍需实际设备记录验证。")
                    .font(.footnote)
                Text("PPG 是光学脉搏波；PRV 是由光学脉搏间距计算的变异性；HealthKit HRV（SDNN）与 ECG 电信号均为独立记录，不与本次短测等同。")
                    .font(.footnote)
            }
            if !state.stage.isBusy {
                PPGWatchContextView(acquisition: state.acquisitionWindow)
                    .id(state.acquisitionWindow)
            }
        }
        .navigationTitle("指尖脉搏信号")
        .onChange(of: state.stage) { _, stage in
            if stage == .completed || stage == .failed {
                handoffPending = false
                uploadReport()
            }
            if stage == .stopped { handoffPending = false }
            if stage == .failed || stage == .stopped { onRejected?() }
            if stage == .completed, let estimate = state.estimate {
                if let window = state.acquisitionWindow, let peaks = state.peakCount,
                   let cv = state.intervalCV, let channel = state.channel,
                   let coverage = state.diagnostics?.contactFraction {
                    let optical = PulseMeasurementSession.Optical(rate: estimate.beatsPerMinute,
                        start: window.lowerBound, end: window.upperBound, peakCount: peaks,
                        coefficientOfVariation: cv, channel: channel, coverage: coverage)
                    let values = state.waveform.map { frame in
                        channel == "green" ? frame.greenLevel : channel == "blue" ? frame.blueLevel : frame.redLevel
                    }
                    let wave = PulseArchive.WaveformSummary(frameCount: values.count,
                        duration: (state.waveform.last?.timestamp ?? 0) - (state.waveform.first?.timestamp ?? 0),
                        minimum: values.min() ?? .nan, maximum: values.max() ?? .nan)
                    do { try PulseLocalArchive.capture(optical, waveform: wave); archiveStatus = "完整本地档案已保存。"; return }
                    catch { archiveStatus = "完整档案保存失败，未另存简要副本，原档案未覆盖。"; return }
                } else { archiveStatus = "质量或时间字段不全，仅保留旧版简要脉率记录。" }
                var raw = UserDefaults.standard.array(forKey: "pulseRecords") as? [[Double]] ?? []
                raw.append([Date().timeIntervalSince1970, estimate.beatsPerMinute])
                UserDefaults.standard.set(Array(raw.suffix(200)), forKey: "pulseRecords")
            }
        }
        .sheet(isPresented: $showingGuide) {
            NavigationStack {
                PPGCaptureGuideView()
                    .navigationTitle("正确放置手指")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showingGuide = false }
                        }
                    }
            }
        }
        .onDisappear { capture.stop() }
        .onChange(of: phase) { _, next in
            // The camera-permission sheet can itself make the scene inactive.
            // Do not cancel that prompt, but stop actual acquisition on interruption.
            if next == .background || (next == .inactive &&
                (state.stage == .acquiring || state.stage == .preparing)) {
                capture.stop()
            }
        }
    }

    @ViewBuilder
    private var statusContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.message).accessibilityLabel("采集状态，\(state.message)")
            switch state.stage {
            case .requestingPermission, .preparing:
                ProgressView()
                Text("相机尚未开始计时，可以停止。").font(.footnote)
            case .acquiring:
                ProgressView(value: state.elapsed, total: PPGCameraCapture.duration)
                    .accessibilityLabel("采集时间进度")
                Text("剩余约 \(max(0, Int(ceil(PPGCameraCapture.duration - state.elapsed)))) 秒")
                    .font(.subheadline.monospacedDigit())
                Text("轻放指腹并保持静止，质量将在结束后评估。").font(.footnote)
            case .completed:
                Label("实验初筛通过", systemImage: "checkmark.circle")
                    .foregroundStyle(HealthTheme.teal)
            case .stopped, .failed:
                Text("本次无有效结果。请按提示调整后重测。").font(.footnote)
            case .idle:
                Text("尚未测量，不显示估算值。").font(.footnote)
            }
        }
        .accessibilityIdentifier("ppg-capture-status")
    }
}

/// Display real optical intensity, not a generated pulse or ECG. Preserve
/// timestamp gaps rather than connecting non-contiguous camera frames.
private struct PPGOpticalTracePlot: View {
    let frames: [PPGCameraFrame]

    private var runs: [[PPGCameraFrame]] {
        var result: [[PPGCameraFrame]] = []
        var current: [PPGCameraFrame] = []
        for frame in frames {
            guard frame.timestamp.isFinite, frame.redLevel.isFinite else {
                if !current.isEmpty { result.append(current); current = [] }
                continue
            }
            if let last = current.last,
               frame.timestamp <= last.timestamp || frame.timestamp - last.timestamp > 0.15 {
                result.append(current)
                current = []
            }
            current.append(frame)
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    var body: some View {
        let origin = frames.first?.timestamp ?? 0
        let segments = runs
        Chart {
            ForEach(Array(segments.enumerated()), id: \.offset) { segment in
                ForEach(Array(segment.element.enumerated()), id: \.offset) { item in
                    if segment.element.count == 1 {
                        PointMark(x: .value("时间（秒）", item.element.timestamp - origin),
                                  y: .value("红通道相对亮度", item.element.redLevel))
                    } else {
                        LineMark(x: .value("时间（秒）", item.element.timestamp - origin),
                                 y: .value("红通道相对亮度", item.element.redLevel),
                                 series: .value("连续片段", segment.offset))
                    }
                }
            }
        }
        .foregroundStyle(HealthTheme.teal)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxisLabel("窗口内时间（秒）")
        .frame(height: 160)
        .accessibilityLabel("相机红通道相对亮度，\(frames.count) 个采样点，\(segments.count) 个连续片段")
        Text("采样 \(frames.count) 点 · 连续片段 \(segments.count) 段 · 相对亮度（无量纲）")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
