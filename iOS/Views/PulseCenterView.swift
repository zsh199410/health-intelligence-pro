import SwiftUI
import HealthKit
import HealthCore
import Charts

/// 把脉中心：系统原生健康数据界面与完整测量流程。
/// Latest Watch/ECG references are independent of optical captures; no waiting flow.
struct PulseCenterView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var dashboardArchive = PulseArchive()
    @State private var dashboardReadFailed = false
    @State private var confirmLegacyClear = false
    private var ink: Color { .primary }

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
    @State private var ecgClass: String?
    @State private var status: String?
    @State private var readRequested = false
    @State private var latestVitals: [Metric: Session.Sample] = [:]
    @State private var latestECGSource: String?
    @State private var lastRefresh: Date?
    @State private var isRefreshing = false
    @State private var latestECGRate: Double?
    @State private var latestECGDate: Date?
    @State private var healthStore = HKHealthStore()

    var body: some View {
        List {
            Section {
                overview
            } header: {
                Text("最近测量")
            } footer: {
                Text("历史记录不代表当前心率。")
            }
            Section("开始测量") {
                    NavigationLink {
                        PPGCaptureView()
                    } label: {
                        featureRow("开始把脉", detail: "约 12 秒 · 自动生成身体状态报告", icon: "waveform.path", tint: .red)
                    }
                    .accessibilityIdentifier("ppg-center-quick-entry")
                    NavigationLink {
                        PPGCaptureView(precision: true)
                    } label: {
                        featureRow("精准把脉", detail: "同侧 3 × 30 秒 · 实验模式，需注意发热", icon: "timer", tint: .blue)
                    }
                    .accessibilityIdentifier("ppg-center-precision-entry")
            }
            Section("手表最新数据") {
                latestVitalsCard
                if let lastRefresh { Text("最近读取：\(lastRefresh.formatted(date: .omitted, time: .standard))").font(.caption).foregroundStyle(.secondary) }
            }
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
                NavigationLink { PulseAssessmentHistoryView() } label: {
                    featureRow("身体报告历史", detail: "保存快照、回看与 PDF", icon: "doc.text", tint: .indigo)
                }
                .accessibilityIdentifier("pulse-assessment-history")
                if let latest = dashboardArchive.newestFirst.first {
                    NavigationLink { PulseReportView(entry: latest) } label: {
                        featureRow("最近报告", detail: "测量依据、局限与 PDF 导出", icon: "doc.text", tint: .indigo)
                    }
                    .accessibilityIdentifier("pulse-dashboard-report")
                }
            } header: { Text("趋势与报告") }
            Section("全身健康观测") {
                NavigationLink {
                    PulseWholeHealthView(optical: dashboardArchive.newestFirst.first?.optical,
                                         watch: latestVitals, ecgRate: latestECGRate,
                                         ecgDate: latestECGDate, ecgSource: latestECGSource)
                } label: {
                    featureRow("全身健康观测", detail: "真实指标、主观症状与记录", icon: "figure.stand", tint: .blue)
                }
                .accessibilityIdentifier("pulse-whole-health")
            }
            Section("中医辅助资料 · 可选") {
                NavigationLink { PulsePalpationView() } label: {
                    featureRow("寸关尺 · 三部九候", detail: "双腕六部、浮中沉三层，共18个手工观察位", icon: "hand.raised", tint: .indigo)
                }
                .accessibilityIdentifier("pulse-palpation-entry")
                NavigationLink { PulseFourExaminationView() } label: {
                    featureRow("四诊合参记录", detail: "望闻问切 · 人工观察与就诊资料", icon: "list.clipboard", tint: .blue)
                }
                .accessibilityIdentifier("pulse-four-exam-entry")
                NavigationLink { ConstitutionStandardScoreView() } label: {
                    featureRow("九种体质计分", detail: "按 GB/T 46939-2025 表格录入", icon: "leaf", tint: .green)
                }

                NavigationLink { ConstitutionObservationView() } label: {
                    featureRow("体质自我观察", detail: "九类观察 · 非国标判定", icon: "leaf", tint: .green)
                }
                .accessibilityIdentifier("pulse-dashboard-constitution")
                NavigationLink { PulseKnowledgeView() } label: {
                    featureRow("二十八脉", detail: "传统术语、分类与搜索", icon: "book", tint: .orange)
                }
                .accessibilityIdentifier("pulse-dashboard-knowledge")
                NavigationLink { PulseOrganKnowledgeView() } label: {
                    featureRow("五脏六腑", detail: "传统脏腑理论与观察边界", icon: "book.closed", tint: .indigo)
                }
                .accessibilityIdentifier("pulse-organ-knowledge")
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
        .refreshable { reloadDashboard(); if readRequested { await refreshLatest() } }
        .task { await poll() }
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
                            Text(item.end.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                            Text(item.sourceLabel).font(.caption2).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("暂无记录").font(.caption).foregroundStyle(Color.secondary)
                    }
                }
                Divider().overlay(Color.secondary.opacity(0.15))
            }
            Text("显示近七天可读取的最新 Watch 样本，非实时测量。各项采集时间可能不同。")
                .font(.footnote).foregroundStyle(Color.secondary)
        }
    }

    private var latestECGCard: some View {
        card {
            if let rate = latestECGRate, let date = latestECGDate {
                LabeledContent("平均心率", value: "\(rate.formatted(.number.precision(.fractionLength(0)))) 次/分")
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                if let latestECGSource { Text(latestECGSource).font(.caption).foregroundStyle(.secondary) }
                if let ecgClass { Text("Apple 系统分类：\(ecgClass)").font(.footnote) }
                if let entry = dashboardArchive.newestFirst.first {
                    LabeledContent("与最近光学脉率绝对差", value: "\(abs(entry.optical.rate - rate).formatted(.number.precision(.fractionLength(1)))) 次/分")
                    Text("光学采集：\(entry.optical.start.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("两次记录相隔约 \(Int(abs(date.timeIntervalSince(entry.optical.start)))) 秒")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("独立历史对照，不代表同时测量或准确性验证。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } else {
                Text("暂无心电图记录。在手表上测一次，这里自动显示最新一条。")
                    .font(.footnote).foregroundStyle(Color.secondary)
            }
        }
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

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 4)
    }

    @MainActor
    private func poll() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "当前设备无法读取健康记录。"; return
        }
        if !readRequested {
            var read: Set<HKObjectType> = [HKObjectType.electrocardiogramType()]
            for vital in vitals {
                if let type = HKQuantityType.quantityType(forIdentifier: vital.identifier) { read.insert(type) }
            }
            do { try await healthStore.requestAuthorization(toShare: [], read: read); readRequested = true }
            catch { status = "健康访问请求失败，请重新进入页面重试。"; return }
        }
        while !Task.isCancelled {
            await refreshLatest()
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
        }
    }

    private func watchReference(_ sample: HKSample, value: Double, now: Date) -> Session.Sample? {
        let device = sample.device
        guard (device?.model == "Watch" || device?.model == "Apple Watch"),
              device?.manufacturer == "Apple Inc.", value.isFinite, value > 0,
              sample.startDate <= sample.endDate, sample.endDate <= now else { return nil }
        let label = [sample.sourceRevision.source.name, device?.hardwareVersion].compactMap { $0 }.joined(separator: " · ")
        return .init(value: value, start: sample.startDate, end: sample.endDate, source: .appleWatch, sourceLabel: label)
    }

    @MainActor
    private func refreshLatest() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        var next: [Metric: Session.Sample] = [:]
        for vital in vitals {
            guard !Task.isCancelled else { return }
            guard let type = HKQuantityType.quantityType(forIdentifier: vital.identifier) else { continue }
            if let sample = await latest(store: healthStore, type: type),
               let item = watchReference(sample, value: sample.quantity.doubleValue(for: unit(for: vital.identifier)) * vital.scale, now: Date()) {
                next[vital.metric] = item
            }
        }
        let ecg = await latestECG(store: healthStore)
        guard !Task.isCancelled else { return }
        latestVitals = next
        if let ecg, let rate = ecg.averageHeartRate?.doubleValue(for: HKUnit.count().unitDivided(by: .minute())),
           let reference = watchReference(ecg, value: rate, now: Date()) {
            latestECGRate = reference.value
            latestECGDate = reference.start
            latestECGSource = reference.sourceLabel
            ecgClass = classificationText(ecg.classification)
        } else {
            latestECGRate = nil; latestECGDate = nil; latestECGSource = nil; ecgClass = nil
        }
        lastRefresh = Date()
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
