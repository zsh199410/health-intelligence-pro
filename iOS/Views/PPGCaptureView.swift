import SwiftUI
import UIKit
import Charts
import HealthCore

struct PPGCaptureView: View {
    @Environment(\.scenePhase) private var phase
    @StateObject private var capture: PPGCameraCapture
    private let precision: Bool
    @State private var series = PulsePrecisionSeries()
    @State private var selectedHand: PulseMeasurementSession.MeasurementHand?
    @State private var attemptHand: PulseMeasurementSession.MeasurementHand?
    @State private var seriesNotice: String?
    @State private var restUntil: Date?
    @State private var clock = Date()

    init(precision: Bool = false) {
        self.precision = precision
        _capture = StateObject(wrappedValue: PPGCameraCapture(precision: precision))
    }

    private var resting: Bool { restUntil.map { clock < $0 } ?? false }
    @State private var showingGuide = false
    @State private var assessment: PulseAssessment?
    @State private var lastAssessment: PulseAssessment?
    @State private var archiveStatus: String?
    @State private var pendingArchiveSave = false
    @State private var showDiagnostics = false
    @State private var showMeasurementNotes = false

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
        if let d = state.diagnostics {
            let leak = PulseAmbientQuality.suspected(contactFraction: d.contactFraction, meanGreen: d.meanGreen, meanBlue: d.meanBlue)
            lines.append("漏光启发式：\(leak ? "疑似漏光，建议遮光后重测" : "未触发（不保证无漏光）")")
            if let quality = PulseAmbientQuality.assess(state.waveform) {
                lines.append("疑似漏光帧：\(quality.suspiciousFrameCount)/\(quality.frameCount)；最长连续 \(quality.longestSuspiciousSeconds.formatted(.number.precision(.fractionLength(2)))) 秒")
            }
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


    @ViewBuilder private var captureControl: some View {
        if state.stage.isBusy {
            Button(role: .cancel) { capture.stop() } label: {
                Label("停止采集", systemImage: "stop.circle.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
                .accessibilityIdentifier("ppg-stop")
        } else {
            Button {
                archiveStatus = nil; lastAssessment = nil; showDiagnostics = false; pendingArchiveSave = false; attemptHand = selectedHand; capture.start()
            } label: {
                Label(state.stage == .idle ? "开始采集" : "重新测量", systemImage: "play.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
                .accessibilityIdentifier(state.stage == .idle ? "ppg-start" : "ppg-retry")
                .disabled(phase != .active || (precision && (selectedHand == nil || resting || series.isComplete)))
        }
    }

    var body: some View {
        PulseScreen {
            if precision {
                PulsePanel("三轮精准把脉 · 实验模式", symbol: "waveform.path") {
                    ProgressView(value: Double(series.rounds.count), total: 3)
                    Text("已完成 \(series.rounds.count)/3 轮，每轮 30 秒，轮间休息至少 15 秒。")
                    Text("本组测量手：" + (series.rounds.first?.hand?.rawValue ?? selectedHand?.rawValue ?? "未标记")).font(.caption)
                        .font(.subheadline)
                    ForEach(Array(series.rounds.enumerated()), id: \.offset) { index, round in
                        LabeledContent("第 \(index + 1) 轮", value: "\(round.rate.formatted(.number.precision(.fractionLength(1)))) 次/分")
                    }
                    if resting, let restUntil {
                        Text("休息剩余 \(max(0, Int(ceil(restUntil.timeIntervalSince(clock))))) 秒")
                            .font(.headline.monospacedDigit())
                    }
                    if let median = series.median {
                        LabeledContent("三轮中位数", value: "\(median.formatted(.number.precision(.fractionLength(1)))) 次/分")
                    }
                    if let spread = series.spread {
                        LabeledContent("最大与最小差值", value: "\(spread.formatted(.number.precision(.fractionLength(1)))) 次/分")
                        Text(series.median == nil ? "三轮差异超过实验阈值，保留原值，不生成合并脉率；可整组重测。" : "三轮差异符合实验重复性阈值，不代表临床准确度。")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("三轮原始记录及整组摘要已写入本地档案。").font(.caption).foregroundStyle(.secondary)
                        Button("重新开始三轮") {
                            series = PulsePrecisionSeries(); seriesNotice = nil; lastAssessment = nil
                            pendingArchiveSave = false
                            // Keep the last rest deadline even for a new series.
                        }
                    }
                    if let seriesNotice { Text(seriesNotice).font(.footnote).foregroundStyle(.secondary) }
                    Text("实验阈值：最大差值不超过 5 次/分；无有效结果则重测，不用其他数据替代。").font(.footnote)
                }
            }
            PulsePanel("测量手", symbol: "waveform.path") {
                Picker("食指所在手", selection: $selectedHand) {
                    Text(precision ? "请选择" : "不标记").tag(nil as PulseMeasurementSession.MeasurementHand?)
                    ForEach(PulseMeasurementSession.MeasurementHand.allCases, id: \.self) {
                        Text($0.rawValue).tag(Optional($0))
                    }
                }
                .pickerStyle(.segmented)
                .disabled(state.stage.isBusy || (precision && !series.rounds.isEmpty) || pendingArchiveSave)
                .accessibilityIdentifier("ppg-measurement-hand")
                Text(precision ? "先选择左手或右手；精准三轮固定同一只手。" : "标记覆盖主镜头的食指所在手；日常趋势尽量使用同一侧。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            PulsePanel("测量", symbol: "waveform.path") {
                statusContent
                if state.stage == .idle || state.stage == .failed || state.stage == .stopped {
                    Label("中指盖闪光灯，食指盖镜头", systemImage: "hand.raised")
                    Label("环境光强时遮住镜头周围", systemImage: "sun.max")
                    Text("放稳后自动开始；如有不适或发热，请立即停止。").font(.footnote).foregroundStyle(.secondary)
                }
                if state.stage == .idle || state.stage == .failed || state.stage == .stopped {
                    if state.stage == .failed, let correction = PPGCorrectionGuide.forRejection(state.rejectCode, message: state.message) {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(correction.title, systemImage: "exclamationmark.circle").font(.headline)
                            if let placement = correction.placement {
                                PPGPhoneBackDiagramView(placement: placement)
                            }
                            Text(correction.instruction).font(.subheadline)
                        }
                    } else {
                        PPGPlacementAnimationView(identifierPrefix: "ppg-inline-guide")
                            .frame(maxWidth: .infinity)
                    }
                }
                Button("查看完整放置指南") { showingGuide = true }
                    .disabled(state.stage.isBusy)
                Text("约 \(Int(capture.measurementDuration)) 秒采集 · 本机提取亮度变化，不保存视频。")
                    .font(.footnote).foregroundStyle(.secondary)
            }

            if let lastAssessment {
                PulsePanel("身体状态报告", symbol: "waveform.path") {
                    Button { assessment = lastAssessment } label: {
                        Label("查看本次身体状态",systemImage:"heart.text.square")
                    }
                    .accessibilityIdentifier("pulse-assessment-result")
                }
            }

            if !state.waveform.isEmpty {
                PulsePanel(state.stage == .completed ? "本次完整指尖光学波形" : "实时指尖光学波形", symbol: "waveform.path") {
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
                if let features = PulseSignalFeatures(intervalsSeconds: estimate.intervals) {
                    PulsePanel("脉搏信号特征", symbol: "waveform.path") {
                        PulseSignalFeaturesView(features: features, duration: state.acquisitionWindow.map { $0.upperBound.timeIntervalSince($0.lowerBound) })
                    }
                }
                PulsePanel("本次脉搏 · 实验估算", symbol: "waveform.path") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("光学脉率", systemImage: "heart.fill").font(.subheadline).foregroundStyle(.red)
                        Text("\(estimate.beatsPerMinute.formatted(.number.precision(.fractionLength(0)))) 次/分")
                            .font(.largeTitle.weight(.semibold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ppg-pulse-result")
                    LabeledContent("有效光学峰间距", value: "\(estimate.intervals.count) 个")
                    LabeledContent("峰间距范围", value: "\(Int((shortest * 1000).rounded()))–\(Int((longest * 1000).rounded())) 毫秒")
                    LabeledContent("实际采样时长", value: "\((last.timestamp - first.timestamp).formatted(.number.precision(.fractionLength(1)))) 秒")
                    LabeledContent("测量手（本人标记）", value: attemptHand?.rawValue ?? "未标记")
                    LabeledContent("来源", value: "本机后置广角相机 · PPG")
                    if let window = state.acquisitionWindow {
                        Text("采集时间：\(window.lowerBound.formatted(timeStyle)) – \(window.upperBound.formatted(timeStyle))")
                            .font(.footnote)
                    } else {
                        Text("绝对采集时间未能对齐；不进行时段匹配。")
                            .font(.footnote)
                    }
                    Text("通过实验初筛不代表医学验证或心律正常。峰间距取自光学脉搏波，不是 ECG R–R 间期。本功能不报告可靠的 PRV/HRV 或压力评分。")
                        .font(.footnote)
                    if let archiveStatus { Text(archiveStatus).font(.footnote).foregroundStyle(.secondary) }
                    if pendingArchiveSave {
                        Button("重试保存本轮") { saveCapture(isRetry: true) }
                        Text("重新测量将放弃尚未保存的本轮；精准模式只累计成功落盘的轮次。").font(.caption).foregroundStyle(.secondary)
                    }
                    Text("本地档案保留通过质量门禁的实际通道亮度序列；不保存视频。旧档案可能只有摘要。").font(.footnote).foregroundStyle(.secondary)
                }
            }

            if state.diagnostics != nil || state.stage == .failed || state.stage == .completed {
                PulsePanel("采集诊断", symbol: "waveform.path") {
                    if let rejectCode = state.rejectCode {
                        Label("拒测原因码：" + rejectCode, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                    Text("诊断仅保留本机，需主动复制或分享。").font(.footnote)
                    DisclosureGroup("信号质量详情", isExpanded: $showDiagnostics) {
                    if let diagnostics = state.diagnostics {
                        LabeledContent("指尖覆盖", value: diagnostics.contactFraction.formatted(.percent.precision(.fractionLength(0))))
                        LabeledContent("红/绿/蓝均值", value: "\(diagnostics.meanRed.formatted(.number.precision(.fractionLength(2)))) / \(diagnostics.meanGreen.formatted(.number.precision(.fractionLength(2)))) / \(diagnostics.meanBlue.formatted(.number.precision(.fractionLength(2))))")
                        LabeledContent("饱和像素", value: diagnostics.meanClippedFraction.formatted(.percent.precision(.fractionLength(1))))
                        LabeledContent("采样", value: "\(diagnostics.frameCount) 帧 · \(diagnostics.framesPerSecond.formatted(.number.precision(.fractionLength(0)))) 帧/秒 · \(diagnostics.duration.formatted(.number.precision(.fractionLength(1)))) 秒")
                    }
                    if let quality = PulseAmbientQuality.assess(state.waveform) {
                        LabeledContent("疑似漏光帧占比", value: quality.fraction.formatted(.percent.precision(.fractionLength(1))))
                        LabeledContent("最长连续疑似漏光", value: quality.longestSuspiciousSeconds.formatted(.number.precision(.fractionLength(2))) + " 秒")
                        Text("阈值为真机实验启发式，仅用于定位采集问题，不是测量光照强度。").font(.caption).foregroundStyle(.secondary)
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
                    }
                    Button("复制诊断报告") {
                        UIPasteboard.general.string = reportText
                    }
                    ShareLink(item: reportText) {
                        Text("分享诊断报告")
                    }
                    Text("仅为通道统计与质量诊断，不含图像，不作健康结论。")
                        .font(.footnote)
                }
            }

            PulsePanel("测量说明", symbol: "waveform.path") {
                DisclosureGroup("信号质量与测量局限", isExpanded: $showMeasurementNotes) {
                Text("采集结束后检查有效时长、帧时序与连续性、曝光、亮度变化、指尖覆盖及峰间距稳定性。任一门禁失败不生成脉率；没有结果不等于正常或异常。")
                Text("采集进度仅表示经过的时间，不是信号质量百分比。现有门槛为实验性，仍需实际设备记录验证。")
                    .font(.footnote)
                Text("PPG 是光学脉搏波；PRV 是由光学脉搏间距计算的变异性；HealthKit HRV（SDNN）与 ECG 电信号均为独立记录，不与本次短测等同。")
                    .font(.footnote)
                }
            }
            if !state.stage.isBusy {
                PPGWatchContextView(acquisition: state.acquisitionWindow)
                    .id(state.acquisitionWindow)
            }
        }
        .safeAreaInset(edge: .bottom) {
            captureControl.controlSize(.large).padding(.horizontal, 20).padding(.vertical, 12).background(.bar)
        }
        .navigationTitle(precision ? "精准把脉" : "指尖脉搏信号")
        .task {
            guard precision else { return }
            while !Task.isCancelled {
                clock = Date()
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: state.stage) { _, stage in
            if stage == .completed { saveCapture(); uploadReport() }
            if stage == .failed { uploadReport() }
            if stage == .failed || stage == .stopped {
                lastAssessment = PulseAssessment(precision:precision,outcome:stage == .failed ? .rejected : .stopped,
                    rounds:[],date:Date(),reason:state.message)
            }
            if precision && (stage == .failed || stage == .stopped) {
                restUntil = Date().addingTimeInterval(PulsePrecisionSeries.restDuration); clock = Date()
                seriesNotice = "本轮无有效结果，休息后重测。"
            }
        }
        .sheet(item: $assessment) { snapshot in
            PulseAssessmentReportView(input:snapshot)
        }
        .sheet(isPresented: $showingGuide) {
            NavigationStack {
                PPGCaptureGuideView(precision: precision)
                    .navigationTitle("正确放置手指")
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { showingGuide = false }
                        }
                    }
            }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            capture.stop()
        }
        .onChange(of: phase) { _, next in
            // The camera-permission sheet can itself make the scene inactive.
            // Do not cancel that prompt, but stop actual acquisition on interruption.
            if next == .background || (next == .inactive &&
                (state.stage == .acquiring || state.stage == .preparing)) {
                capture.stop()
            }
        }
    }

    /// 机主授权：诊断报告自动回传自有 NAS，免录屏。
    private func uploadReport() {
        let text = reportText
        guard let url = URL(string: "https://ppg.vip668.xin/report") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("268f78f39ceb526777ef7b0f76031ea363ee942473857f64", forHTTPHeaderField: "X-Report-Key")
        request.httpBody = Data(text.utf8)
        URLSession.shared.dataTask(with: request).resume()
    }

    private func saveCapture(isRetry: Bool = false) {
        guard state.stage == .completed, let estimate = state.estimate,
              estimate.beatsPerMinute.isFinite, estimate.beatsPerMinute > 0 else { return }
        if precision && !isRetry {
            restUntil = Date().addingTimeInterval(PulsePrecisionSeries.restDuration); clock = Date()
        }
        pendingArchiveSave = false
        guard let window = state.acquisitionWindow, let peaks = state.peakCount,
              let cv = state.intervalCV, let channel = state.channel,
              let coverage = state.diagnostics?.contactFraction else {
            archiveStatus = "本次采集时间或质量字段缺失，未保存。请重新测量。"
            if precision { seriesNotice = "本轮未计入三轮，休息后请重测。" }
            // Never use the save timestamp as a substitute for acquisition time.
            let rejected = PulseAssessment(precision: precision, outcome: .rejected, rounds: [],
                date: Date(), reason: "缺少真实采集时间或质量字段，本次无法形成完整记录。")
            lastAssessment = rejected
            return
        }
        let optical = PulseMeasurementSession.Optical(rate: estimate.beatsPerMinute,
            start: window.lowerBound, end: window.upperBound, peakCount: peaks,
            coefficientOfVariation: cv, channel: channel, coverage: coverage, hand: attemptHand)
        if precision {
            var candidate = series
            guard candidate.append(optical) == .accepted else {
                seriesNotice = "本轮未满足完整采集或休息要求，请重测。"; return
            }
        }
        let values = state.waveform.map { frame in
            channel == "green" ? frame.greenLevel : channel == "blue" ? frame.blueLevel : frame.redLevel
        }
        let wave = PulseArchive.WaveformSummary(frameCount: values.count,
            duration: (state.waveform.last?.timestamp ?? 0) - (state.waveform.first?.timestamp ?? 0),
            minimum: values.min() ?? .nan, maximum: values.max() ?? .nan)
        let trace: PulseArchive.Trace?
        if let first = state.waveform.first {
            trace = PulseArchive.Trace(channel: channel, points: zip(state.waveform, values).map {
                .init(seconds: $0.0.timestamp - first.timestamp, intensity: $0.1)
            })
        } else { trace = nil }
        do {
            let features = PulseSignalFeatures(intervalsSeconds: estimate.intervals)
            let validFeatures = features.flatMap { $0.coverage(of: window.upperBound.timeIntervalSince(window.lowerBound)) == nil ? nil : $0 }
            if precision {
                series = try PulseLocalArchive.capturePrecisionRound(optical, prior: series,
                    waveform: wave, trace: trace, signalFeatures: validFeatures)
                seriesNotice = series.isComplete ? "三轮原值及重复性分析已保存。" : "本轮已保存并纳入重复性分析。"
            } else {
                try PulseLocalArchive.capture(optical, waveform: wave, trace: trace, signalFeatures: validFeatures)
            }
            archiveStatus = "已保存至本地把脉档案。"
            if !precision || series.isComplete {
                let snapshot = PulseAssessment(precision:precision,
                    outcome:precision && series.median == nil ? .inconsistent : .accepted,
                    rounds:precision ? series.rounds : [optical],date:Date())
                lastAssessment = snapshot
                assessment = snapshot
            }
        } catch {
            archiveStatus = "档案保存未确认；原文件不会被空档案覆盖。可重试保存。"
            pendingArchiveSave = true
            if precision { seriesNotice = "本轮尚未计入三轮进度。" }
        }
    }

    private var failureAdvice: String {
        let message = state.message
        if message.contains("漏光") || message.contains("环境光") {
            return "这次没测成：光漏进来了。关灯或用另一只手遮光，再测一次。"
        }
        if message.contains("盖") || message.contains("覆盖") {
            return "这次没测成：手指没盖严。中指盖闪光灯、食指盖镜头，贴紧再测。"
        }
        if message.contains("动") || message.contains("稳定") {
            return "这次没测成：手指动了。把手放桌上稳住，轻盖不动再测。"
        }
        return "这次没测成：遮光、两指盖严、保持不动，再测一次。"
    }

    @ViewBuilder
    private var statusContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(state.message).font(.headline).accessibilityLabel("采集状态，\(state.message)")
            switch state.stage {
            case .requestingPermission, .preparing:
                ProgressView()
                Text("相机尚未开始计时，可以停止。").font(.footnote)
            case .acquiring:
                if state.elapsed > 0 {
                    ProgressView(value: min(max(0, state.elapsed), capture.measurementDuration), total: capture.measurementDuration)
                        .accessibilityLabel("采集时间进度")
                    Text("剩余约 \(max(0, Int(ceil(capture.measurementDuration - state.elapsed)))) 秒")
                        .font(.subheadline.monospacedDigit())
                } else {
                    ProgressView()
                    Text("先放好手指：中指盖闪光灯、食指盖镜头，盖严别漏光。放稳后自动开始。").font(.subheadline)
                }
                if state.message.contains("漏光") || state.message.contains("环境光") {
                    Label("漏光了：用另一只手挡住周围的光，手指轻盖别用力压。", systemImage: "sun.max").font(.footnote)
                } else if state.message.contains("未盖严") || state.message.contains("盖严") {
                    Label("没盖严：食指盖镜头、中指盖闪光灯，两根手指都贴紧。", systemImage: "hand.raised").font(.footnote)
                }
                Text("轻盖就行，别用力压；保持不动，测完自动出结果。").font(.footnote)
            case .completed:
                Label("测好了，看结果", systemImage: "checkmark.circle")
                    .foregroundStyle(HealthTheme.teal)
            case .stopped, .failed:
                Text(failureAdvice).font(.footnote)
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
