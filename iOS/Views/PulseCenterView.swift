import SwiftUI
import HealthKit
import HealthCore
import Charts

/// 把脉中心：系统原生健康数据界面与完整测量流程。
/// 顺序固定：静坐准备 → 手表现测基线（心率/HRV/血氧/呼吸）→ 手机两指把脉
/// → 手表心电图 → 同步汇总。基线与心电图实时轮询 HealthKit，
/// 按样本时间戳判定是否同一次测量，不拿旧数凑。
struct PulseCenterView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var dashboardArchive = PulseArchive()
    @State private var dashboardReadFailed = false
    @State private var confirmLegacyClear = false
    private var ink: Color { .primary }
    private var cinnabar: Color { .accentColor }
    private var gold: Color { .secondary }
    private var celadon: Color { .primary }

    private typealias Session = PulseMeasurementSession
    private typealias Metric = Session.Metric

    private struct Vital: Identifiable {
        let metric: Metric
        let name: String
        let unit: String
        let identifier: HKQuantityTypeIdentifier
        let scale: Double
        var id: Metric { metric }
    }

    private let vitals = [
        Vital(metric: .heartRate, name: "心率", unit: "次/分", identifier: .heartRate, scale: 1),
        Vital(metric: .hrvSDNN, name: "心率变异性 SDNN", unit: "毫秒", identifier: .heartRateVariabilitySDNN, scale: 1),
        Vital(metric: .oxygenSaturation, name: "血氧", unit: "%", identifier: .oxygenSaturation, scale: 100),
        Vital(metric: .respiratoryRate, name: "呼吸频率", unit: "次/分", identifier: .respiratoryRate, scale: 1)
    ]
    @State private var session: Session?
    @State private var stepIndex = 0
    @State private var requestedAt: Date?
    @State private var clock = Date()
    @State private var ecgClass: String?
    @State private var status: String?
    @State private var readRequested = false
    @State private var latestVitals: [Metric: (value: Double, date: Date)] = [:]
    @State private var latestECGRate: Double?
    @State private var latestECGDate: Date?
    @State private var healthStore = HKHealthStore()
    private let baselineTimeout: TimeInterval = 90
    private let ecgTimeout: TimeInterval = 120

    private var activeVital: Vital? {
        guard session?.phase == .baseline, vitals.indices.contains(stepIndex) else { return nil }
        return vitals[stepIndex]
    }

    private var running: Bool {
        guard let phase = session?.phase else { return false }
        return phase != .summary && phase != .cancelled
    }

    var body: some View {
        List {
            Section {
                overview
            } header: {
                Text("最近测量")
            } footer: {
                Text("历史记录不代表当前心率。")
            }
            if !running {
                Section("开始测量") {
                    NavigationLink {
                        PPGCaptureView()
                    } label: {
                        featureRow("快速把脉", detail: "约 12 秒 · 手机光学脉搏", icon: "waveform.path", tint: .red)
                    }
                    .accessibilityIdentifier("ppg-center-quick-entry")
                    featureRow("精准把脉", detail: "3 × 30 秒 · 尚未开放", icon: "timer", tint: .secondary)
                        .accessibilityLabel("精准把脉，三轮三十秒，尚未开放")
                }
            }
            Section("手表最新数据") { latestVitalsCard }
            Section("最新心电图") { latestECGCard }
            if let status {
                Section { Text(status).foregroundStyle(.secondary) }
            }
            Section {
                trendPreview
                NavigationLink { PulseArchiveView() } label: {
                    featureRow("把脉档案", detail: "全部记录、质量字段与心电对照", icon: "chart.xyaxis.line", tint: .blue)
                }
                .accessibilityIdentifier("pulse-dashboard-archive")
                if let latest = dashboardArchive.newestFirst.first {
                    NavigationLink { PulseReportView(entry: latest) } label: {
                        featureRow("最近报告", detail: "测量依据、局限与 PDF 导出", icon: "doc.text", tint: .indigo)
                    }
                    .accessibilityIdentifier("pulse-dashboard-report")
                }
            } header: { Text("趋势与报告") }
            Section("中医健康管理") {
                NavigationLink { ConstitutionObservationView() } label: {
                    featureRow("体质自我观察", detail: "九类观察 · 非国标判定", icon: "leaf", tint: .green)
                }
                .accessibilityIdentifier("pulse-dashboard-constitution")
                NavigationLink { PulseKnowledgeView() } label: {
                    featureRow("二十八脉", detail: "传统术语、分类与搜索", icon: "book", tint: .orange)
                }
                .accessibilityIdentifier("pulse-dashboard-knowledge")
            }
            if !records.isEmpty {
                Section("旧版简要记录") { recordsCard }
            }
            Section {
                Label("测量说明", systemImage: "info.circle").font(.headline)
                Text("手机光学脉搏不等于寸关尺切诊。各项为分步测量，不代表同时或逐搏同步。本页不作疾病诊断。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("把脉中心")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { reloadDashboard() }
        .refreshable { reloadDashboard() }
        .task { await poll() }
        .task { await tick() }
        .onChange(of: session?.phase) { _, phase in
            guard phase == .summary, let session else { return }
            do { try PulseLocalArchive.session(session, ecgClassification: ecgClass); reloadDashboard() }
            catch { status = "完整档案保存失败，旧记录未覆盖。" }
        }
        .confirmationDialog("清除旧版简要记录？", isPresented: $confirmLegacyClear, titleVisibility: .visible) {
            Button("清除", role: .destructive) {
                UserDefaults.standard.removeObject(forKey: "pulseRecords")
                status = "旧版简要记录已清除。"
            }
            Button("取消", role: .cancel) {}
        }
    }

    private func reloadDashboard() {
        do { dashboardArchive = try PulseLocalArchive.load(); dashboardReadFailed = false }
        catch { dashboardArchive = PulseArchive(); dashboardReadFailed = true }
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("光学脉率", systemImage: "heart.fill")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.red)
            if let entry = dashboardArchive.newestFirst.first {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(entry.optical.rate.formatted(.number.precision(.fractionLength(0...1))))
                            .font(.system(.largeTitle, design: .default).weight(.semibold)).monospacedDigit()
                        Text("次/分").foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading) {
                        Text(entry.optical.rate.formatted(.number.precision(.fractionLength(0...1))))
                            .font(.title.bold()).monospacedDigit()
                        Text("次/分").foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("pulse-dashboard-latest-rate")
                Text(entry.optical.start.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                LazyVGrid(columns: dashboardColumns, alignment: .leading, spacing: 16) {
                    metric("检出峰数", value: "\(entry.optical.peakCount)", unit: "个")
                    metric("指尖覆盖", value: entry.optical.coverage.formatted(.percent.precision(.fractionLength(0))), unit: "")
                    metric("峰间距变异", value: entry.optical.coefficientOfVariation.formatted(.percent.precision(.fractionLength(1))), unit: "")
                    metric("实际采集", value: entry.optical.end.timeIntervalSince(entry.optical.start).formatted(.number.precision(.fractionLength(1))), unit: "秒")
                }
                Divider()
                Text("同一档案的独立对照").font(.subheadline.weight(.semibold))
                LazyVGrid(columns: dashboardColumns, alignment: .leading, spacing: 12) {
                    metric("Watch 心率", value: watchRate(entry), unit: watchRate(entry) == "—" ? "" : "次/分")
                    metric("ECG 心率", value: ecgRate(entry), unit: ecgRate(entry) == "—" ? "" : "次/分")
                    metric("ECG 绝对差", value: entry.session?.opticalECGDifference?.formatted(.number.precision(.fractionLength(1))) ?? "—", unit: entry.session?.opticalECGDifference == nil ? "" : "次/分")
                }
                Text("— 表示无本次有效对照。").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("—").font(.largeTitle.weight(.semibold)).accessibilityHidden(true)
                Text(dashboardReadFailed ? "档案暂不可读取" : "暂无有效测量")
                    .font(.headline)
                    .accessibilityIdentifier("pulse-dashboard-empty")
                Text(dashboardReadFailed ? "下拉重试，不覆盖原文件。" : "完成有效采集后，最近脉率和质量信息将显示在这里。")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var dashboardColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), alignment: .leading), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    private func metric(_ title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(unit.isEmpty ? value : "\(value) \(unit)")
                .font(.headline).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func watchRate(_ entry: PulseArchive.Entry) -> String {
        guard let reading = entry.session?.baseline[.heartRate], reading.status == .synchronized,
              let value = reading.sample?.value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    private func ecgRate(_ entry: PulseArchive.Entry) -> String {
        guard let reading = entry.session?.ecg, reading.status == .synchronized,
              let value = reading.sample?.value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    private func featureRow(_ title: String, detail: String, icon: String, tint: Color) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var trendPreview: some View {
        let recent = Array(dashboardArchive.newestFirst.prefix(10))
        if recent.isEmpty {
            Label("暂无趋势记录", systemImage: "chart.xyaxis.line")
                .foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("最近 \(recent.count) 次光学脉率").font(.headline)
                Chart(recent) { entry in
                    PointMark(x: .value("采集时间", entry.optical.start), y: .value("脉率", entry.optical.rate))
                        .foregroundStyle(Color.red)
                }
                .chartYAxisLabel("次/分")
                .frame(height: 130)
                .accessibilityLabel("最近光学脉率记录，具体数值见把脉档案")
                Text("仅显示实际记录点，不补齐缺失数据。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }


    private var latestVitalsCard: some View {
        card {
            ForEach(vitals) { vital in
                HStack(alignment: .firstTextBaseline) {
                    Text(vital.name).foregroundStyle(ink)
                    Spacer()
                    if let item = latestVitals[vital.metric] {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(item.value.formatted(.number.precision(.fractionLength(0...1)))) \(vital.unit)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                            Text(timeText(item.date)).font(.caption).foregroundStyle(Color.secondary)
                        }
                    } else {
                        Text("暂无记录").font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Divider().overlay(Color.secondary.opacity(0.15))
            }
            Text("直接取手表最新一条记录，不等待、不凑数；时间越近对照越准。")
                .font(.footnote).foregroundStyle(Color.secondary)
        }
    }

    private var latestECGCard: some View {
        card {
            if let rate = latestECGRate, let date = latestECGDate {
                LabeledContent("平均心率", value: "\(rate.formatted(.number.precision(.fractionLength(0)))) 次/分")
                Text(timeText(date)).font(.caption).foregroundStyle(Color.secondary)
                if let ecgClass { Text("Apple 系统分类：\(ecgClass)").font(.footnote) }
                if let entry = dashboardArchive.newestFirst.first {
                    Text("与最近把脉相差 \(abs(entry.optical.rate - rate).formatted(.number.precision(.fractionLength(1)))) 次/分")
                        .font(.footnote)
                }
            } else {
                Text("暂无心电图记录。在手表上测一次，这里自动显示最新一条。")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
        }
    }

    private var flowCard: some View {
        card {
            Text("测量进度").font(.headline)
            ProgressView(value: Double(completedStages), total: 5)
                .accessibilityLabel("测量阶段进度")
                .accessibilityValue("\(completedStages) / 5 个阶段")
            Text("流程进度不代表信号质量。").font(.caption).foregroundStyle(.secondary)
            stepRow(1, "静坐准备", "静坐 30 秒，前臂放桌上，手指保暖")
            stepRow(2, "手表基线", "逐项等待新样本；设备不支持时可明确跳过")
            stepRow(3, "手机两指把脉", "中指盖闪光灯、食指盖镜头")
            stepRow(4, "手表心电图", "在手表完成心电图，再等待健康记录同步")
            stepRow(5, "汇总", "保留各项原始读数，按阶段核对")
            if let current = session {
                switch current.phase {
                case .preparation:
                    let remaining = max(0, Int(ceil(30 - clock.timeIntervalSince(current.createdAt))))
                    Text("静坐准备 · 剩余 \(remaining) 秒").monospacedDigit()
                    Button("开始手表基线") { beginBaseline() }
                        .buttonStyle(.borderedProminent).tint(cinnabar)
                        .disabled(remaining > 0)
                case .baseline:
                    Text("正在测量：\(activeVital?.name ?? "基线")").font(.subheadline)
                case .optical:
                    Text(current.opticalStatus == .rejected ? "上次采集未通过，请重测。" : "等待有效手机把脉结果。")
                        .font(.subheadline)
                    NavigationLink {
                        PPGCaptureView(
                            onBegin: { beginCapture(id: current.id) },
                            onRejected: { rejectCapture(id: current.id) },
                            onAccept: { acceptCapture($0, id: current.id) }
                        )
                    } label: {
                        Label("进入本次手机把脉", systemImage: "waveform.path.ecg")
                    }
                    .accessibilityIdentifier("ppg-center-session-entry")
                    .buttonStyle(.borderedProminent).tint(cinnabar)
                case .ecg:
                    Text("等待本次手表心电图同步").font(.subheadline)
                case .summary:
                    Text(current.hasCompleteComparison ? "完整流程已汇总" : "部分项目已跳过 · 部分报告")
                        .font(.subheadline)
                case .cancelled:
                    Text("本次流程已取消").font(.subheadline)
                }
            }
            if running {
                Button("取消本次流程", role: .destructive) {
                    guard var current = session else { return }
                    current.cancel()
                    session = current
                    status = "已取消，未生成完整报告。"
                }
            }
            if let status { Text(status).font(.footnote).foregroundStyle(Color.secondary) }
        }
    }

    private var vitalsCard: some View {
        card {
            Text("手表基线 · 逐项同步").font(.headline).foregroundStyle(celadon)
            Text("HRV、血氧和呼吸不保证可即时触发；缺失不等于正常或异常。")
                .font(.footnote).foregroundStyle(Color.secondary)
            ForEach(vitals) { vital in
                let reading = session?.baseline[vital.metric]
                let active = activeVital?.metric == vital.metric
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(vital.name).foregroundStyle(ink)
                        Spacer()
                        if let sample = reading?.sample, reading?.status == .synchronized {
                            Text("\(sample.value.formatted(.number.precision(.fractionLength(0...1)))) \(vital.unit)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                        }
                    }
                    Text(readingLabel(reading, active: active)).font(.caption)
                        .foregroundStyle(reading?.status == .synchronized ? celadon : Color.secondary)
                    if let sample = reading?.sample {
                        Text("\(sample.sourceLabel) · \(timeText(sample.end))")
                            .font(.caption).foregroundStyle(Color.secondary)
                    }
                    if active {
                        if reading?.status == .timedOut {
                            Button("重新等待此项") {
                                guard var current = session else { return }
                                current.retryBaseline(vital.metric)
                                session = current; requestedAt = Date()
                            }
                        } else if let requestedAt {
                            Text("等待新样本 · 剩余 \(max(0, Int(ceil(baselineTimeout - clock.timeIntervalSince(requestedAt))))) 秒")
                                .font(.caption.monospacedDigit())
                        }
                        Button("跳过此项") { skipVital(vital.metric) }.buttonStyle(.bordered)
                    }
                }
                Divider().overlay(Color.secondary.opacity(0.15))
            }
        }
    }

    private var ecgCard: some View {
        card {
            Text("手表心电图 · 独立对照").font(.headline).foregroundStyle(celadon)
            let reading = session?.ecg
            Text(readingLabel(reading, active: session?.phase == .ecg)).font(.caption)
            if let sample = reading?.sample, reading?.status == .synchronized {
                LabeledContent("平均心率", value: "\(sample.value.formatted(.number.precision(.fractionLength(0)))) 次/分")
                Text("\(sample.sourceLabel) · \(timeText(sample.start)) – \(timeText(sample.end))")
                    .font(.caption)
                if let ecgClass { Text("Apple 系统分类：\(ecgClass)").font(.footnote) }
            }
            if let current = session, current.phase == .ecg {
                if current.ecg.status == .timedOut {
                    Button("重新等待心电图") {
                        guard var value = session else { return }
                        value.retryECG(at: Date()); session = value
                    }
                } else {
                    Text("等待新记录 · 剩余 \(max(0, Int(ceil(ecgTimeout - clock.timeIntervalSince(current.phaseStartedAt))))) 秒")
                        .font(.caption.monospacedDigit())
                }
                Button("跳过心电图") {
                    guard var value = session else { return }
                    value.skipECG(); _ = value.finish(at: Date()); session = value
                }.buttonStyle(.bordered)
            } else if reading?.status != .synchronized {
                Text("有效手机把脉完成后，再在手表上测心电图。")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
        }
    }

    private func readingLabel(_ reading: Session.Reading?, active: Bool) -> String {
        switch reading?.status {
        case .synchronized: return "已同步 · 本次阶段"
        case .outsideSession: return "非本次阶段 · 不纳入比较"
        case .timedOut: return "等待超时 · 重试或跳过"
        case .skipped: return "已跳过 · 无本次结果"
        case .rejected: return "未通过校验"
        case .waiting: return active ? "测量中 · 等待新样本" : "待测"
        default: return "待测"
        }
    }

    private func startSession() {
        clock = Date()
        session = Session(createdAt: clock)
        stepIndex = 0; requestedAt = nil; ecgClass = nil; status = nil
    }

    private func beginBaseline() {
        guard var current = session, Date().timeIntervalSince(current.createdAt) >= 30 else { return }
        let now = Date()
        guard current.beginBaseline(at: now) else { return }
        session = current; stepIndex = 0; requestedAt = now
    }

    private func advanceVital() {
        guard var current = session, current.phase == .baseline else { return }
        stepIndex += 1
        let now = Date()
        if vitals.indices.contains(stepIndex) { requestedAt = now }
        else { _ = current.beginOptical(at: now); session = current; requestedAt = nil }
    }

    private func skipVital(_ metric: Metric) {
        guard activeVital?.metric == metric, var current = session else { return }
        current.skipBaseline(metric); session = current; advanceVital()
    }

    private func beginCapture(id: UUID) {
        guard var current = session, current.id == id, current.phase == .optical else { return }
        if current.beginOpticalAttempt(at: Date()) { session = current }
    }

    private func rejectCapture(id: UUID) {
        guard var current = session, current.id == id, current.phase == .optical else { return }
        _ = current.receiveOptical(nil, qualityPassed: false, now: Date())
        session = current
    }

    private func acceptCapture(_ optical: Session.Optical, id: UUID) -> Bool {
        guard var current = session, current.id == id, current.phase == .optical else { return false }
        let now = Date()
        let accepted = current.receiveOptical(optical, qualityPassed: true, now: now)
        let advanced = accepted && current.beginECG(at: now)
        session = current
        return advanced
    }

    private var records: [(Date, Double)] {
        let raw = UserDefaults.standard.array(forKey: "pulseRecords") as? [[Double]] ?? []
        return raw.compactMap { pair in
            pair.count == 2 && pair[0].isFinite && pair[1].isFinite && pair[1] > 0 ? (Date(timeIntervalSince1970: pair[0]), pair[1]) : nil
        }.sorted { $0.0 > $1.0 }
    }

    private var recordsCard: some View {
        card {
            ForEach(Array(records.prefix(10).enumerated()), id: \.offset) { _, record in
                LabeledContent(record.0.formatted(date: .abbreviated, time: .shortened),
                               value: "\(record.1.formatted(.number.precision(.fractionLength(0)))) 次/分")
            }
            Text("旧记录不含完整质量字段，独立展示。").font(.caption).foregroundStyle(.secondary)
            Button("清除旧版记录", role: .destructive) { confirmLegacyClear = true }
        }
    }

    private var summaryCard: some View {
        card {
            Text("同步汇总")
                .font(.headline)
                .foregroundStyle(celadon)
            Text(summaryText)
                .font(.subheadline)
                .foregroundStyle(Color.primary)
            if let session, session.phase == .summary, let optical = session.optical {
                NavigationLink("查看与导出综合报告") {
                    let archived = (try? PulseLocalArchive.load())?.entries.first { $0.optical == optical && $0.session?.id == session.id }
                    PulseReportView(entry: archived ?? PulseArchive.Entry(id: session.id, optical: optical, waveform: nil, session: session, ecgClassification: ecgClass))
                }.buttonStyle(.bordered)
            }
        }
    }

    private var summaryText: String {
        guard let current = session, current.phase == .summary, let optical = current.optical else {
            return "完成有效手机把脉与心电图步骤后汇总。历史样本不会填补缺失值。"
        }
        var parts = ["手机光学脉率 \(optical.rate.formatted(.number.precision(.fractionLength(0)))) 次/分",
                     "检出峰 \(optical.peakCount) 个 · 峰间距变异系数 \(optical.coefficientOfVariation.formatted(.percent.precision(.fractionLength(1))))",
                     "通道 \(optical.channel) · 指尖覆盖 \(optical.coverage.formatted(.percent.precision(.fractionLength(0))))"]
        if let hr = current.baseline[.heartRate], hr.status == .synchronized, let sample = hr.sample {
            parts.append("手表基线心率 \(sample.value.formatted(.number.precision(.fractionLength(0)))) 次/分 · 与光学相差 \(abs(sample.value - optical.rate).formatted(.number.precision(.fractionLength(1))))")
        }
        if let diff = current.opticalECGDifference, let ecg = current.ecg.sample {
            parts.append("ECG \(ecg.value.formatted(.number.precision(.fractionLength(0)))) 次/分 · 与光学相差 \(diff.formatted(.number.precision(.fractionLength(1)))) 次/分")
            if diff > 3 { parts.append("超过实验复测阈值 3 次/分，建议静息后复测。") }
        } else { parts.append("缺少本次 ECG，不计算心电差值。") }
        let missing = vitals.filter { current.baseline[$0.metric]?.status != .synchronized }.map(\.name)
        if !missing.isEmpty { parts.append("缺失基线：" + missing.joined(separator: "、")) }
        parts.append("各项为分步测量，不代表同时或逐搏同步。不强行平均、不作疾病诊断。")
        return parts.joined(separator: "\n")
    }

    private var completedStages: Int {
        switch session?.phase {
        case .baseline: return 1
        case .optical: return 2
        case .ecg: return 3
        case .summary: return 5
        default: return 0
        }
    }

    private func stepRow(_ index: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: index <= completedStages ? "checkmark.circle.fill" : index == completedStages + 1 && running ? "circle.inset.filled" : "circle")
                .foregroundStyle(index <= completedStages ? Color.green : index == completedStages + 1 && running ? Color.accentColor : Color.secondary)
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(index <= completedStages ? "阶段已结束" : index == completedStages + 1 && running ? "当前阶段" : "待开始")
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    @MainActor
    private func tick() async {
        while !Task.isCancelled {
            clock = Date()
            if var current = session {
                if let vital = activeVital, let requestedAt,
                   clock.timeIntervalSince(requestedAt) >= baselineTimeout {
                    current.timeoutBaseline(vital.metric); session = current
                } else if current.phase == .ecg,
                          clock.timeIntervalSince(current.phaseStartedAt) >= ecgTimeout {
                    current.timeoutECG(); session = current
                }
            }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
        }
    }

    @MainActor
    private func poll() async {
        while !Task.isCancelled {
            if true {
                if HKHealthStore.isHealthDataAvailable() {
                    if !readRequested {
                        var read: Set<HKObjectType> = [HKObjectType.electrocardiogramType()]
                        for vital in vitals {
                            if let type = HKQuantityType.quantityType(forIdentifier: vital.identifier) { read.insert(type) }
                        }
                        do {
                            try await healthStore.requestAuthorization(toShare: [], read: read)
                            readRequested = true
                        } catch { status = "健康访问请求失败；可重试或跳过。" }
                    }
                    if !Task.isCancelled, readRequested { await refreshLatest() }
                } else { status = "当前设备无法读取健康记录；可跳过。" }
            }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
    }

    @MainActor
    private func refreshLatest() async {
        for vital in vitals {
            guard let type = HKQuantityType.quantityType(forIdentifier: vital.identifier) else { continue }
            if let sample = await latest(store: healthStore, type: type) {
                let value = sample.quantity.doubleValue(for: unit(for: vital.identifier)) * vital.scale
                latestVitals[vital.metric] = (value, sample.endDate)
            }
        }
        if let ecg = await latestECG(store: healthStore),
           let rate = ecg.averageHeartRate?.doubleValue(for: HKUnit.count().unitDivided(by: .minute())) {
            latestECGRate = rate
            latestECGDate = ecg.startDate
            ecgClass = classificationText(ecg.classification)
        }
    }

    @MainActor
    private func refresh() async {
        guard let initial = session else { return }
        if let vital = activeVital, let cutoff = requestedAt,
           initial.baseline[vital.metric]?.status != .timedOut,
           let type = HKQuantityType.quantityType(forIdentifier: vital.identifier) {
            let sample = await latest(store: healthStore, type: type)
            guard !Task.isCancelled, var current = session, current.id == initial.id,
                  activeVital?.metric == vital.metric, requestedAt == cutoff,
                  current.baseline[vital.metric]?.status != .timedOut else { return }
            if Date().timeIntervalSince(cutoff) >= baselineTimeout {
                current.timeoutBaseline(vital.metric); session = current; return
            }
            if let sample {
                let value = sample.quantity.doubleValue(for: unit(for: vital.identifier)) * vital.scale
                let reference = referenceSample(sample, value: value)
                let accepted = current.receiveBaseline(reference, for: vital.metric, now: Date(), requestedSince: cutoff)
                session = current
                if accepted { advanceVital() }
            }
        } else if initial.phase == .ecg, initial.ecg.status != .timedOut {
            let ecg = await latestECG(store: healthStore)
            guard !Task.isCancelled, var current = session, current.id == initial.id,
                  current.phase == .ecg, current.phaseStartedAt == initial.phaseStartedAt,
                  current.ecg.status != .timedOut else { return }
            if Date().timeIntervalSince(current.phaseStartedAt) >= ecgTimeout {
                current.timeoutECG(); session = current; return
            }
            if let ecg, let rate = ecg.averageHeartRate?.doubleValue(for: HKUnit.count().unitDivided(by: .minute())) {
                if current.receiveECG(referenceSample(ecg, value: rate), now: Date()) {
                    ecgClass = classificationText(ecg.classification)
                    _ = current.finish(at: Date())
                }
                session = current
            }
        }
    }

    private func referenceSample(_ sample: HKSample, value: Double) -> Session.Sample {
        let device = sample.device
        let verified = (device?.model == "Watch" || device?.model == "Apple Watch") &&
                       device?.manufacturer == "Apple Inc."
        let source: Session.Source = verified ? .appleWatch : .unknown
        let label = [sample.sourceRevision.source.name, device?.hardwareVersion].compactMap { $0 }.joined(separator: " · ")
        return .init(value: value, start: sample.startDate, end: sample.endDate, source: source, sourceLabel: label)
    }

    private func watchPredicate() -> NSPredicate {
        let end = Date()
        return NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(withDeviceProperty: HKDevicePropertyKeyModel, allowedValues: ["Watch", "Apple Watch"]),
            HKQuery.predicateForObjects(withDeviceProperty: HKDevicePropertyKeyManufacturer, allowedValues: ["Apple Inc."]),
            HKQuery.predicateForSamples(withStart: end.addingTimeInterval(-7 * 24 * 3600), end: end, options: [.strictStartDate, .strictEndDate])
        ])
    }

    private func unit(for identifier: HKQuantityTypeIdentifier) -> HKUnit {
        switch identifier {
        case .heartRate, .respiratoryRate:
            return HKUnit.count().unitDivided(by: .minute())
        case .heartRateVariabilitySDNN:
            return .secondUnit(with: .milli)
        case .oxygenSaturation:
            return .percent()
        default:
            return .count()
        }
    }

    private func latest(store: HKHealthStore, type: HKQuantityType) async -> HKQuantitySample? {
        await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
            let query = HKSampleQuery(sampleType: type, predicate: watchPredicate(), limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                continuation.resume(returning: samples?.first as? HKQuantitySample)
            }
            store.execute(query)
        }
    }

    private func latestECG(store: HKHealthStore) async -> HKElectrocardiogram? {
        await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
            let query = HKSampleQuery(sampleType: HKObjectType.electrocardiogramType(), predicate: watchPredicate(), limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                continuation.resume(returning: samples?.first as? HKElectrocardiogram)
            }
            store.execute(query)
        }
    }

    private func classificationText(_ status: HKElectrocardiogram.Classification) -> String {
        switch status {
        case .sinusRhythm: return "窦性心律"
        case .atrialFibrillation: return "心房颤动"
        case .inconclusiveLowHeartRate: return "心率过低，无法分类"
        case .inconclusiveHighHeartRate: return "心率过高，无法分类"
        case .inconclusiveOther: return "无法分类"
        case .unrecognized: return "未识别"
        case .notSet: return "未设置"
        @unknown default: return "系统分类"
        }
    }
}
