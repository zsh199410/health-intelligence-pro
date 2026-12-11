import SwiftUI
import HealthKit
import HealthCore

/// 把脉中心：中医风格完整把脉流程。
/// 顺序固定：静坐准备 → 手表现测基线（心率/HRV/血氧/呼吸）→ 手机两指把脉
/// → 手表心电图 → 同步汇总。基线与心电图实时轮询 HealthKit，
/// 按样本时间戳判定是否同一次测量，不拿旧数凑。
struct PulseCenterView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .headline) private var stepSize = 28.0
    private var paper: Color { colorScheme == .dark ? Color(red: 0.10, green: 0.14, blue: 0.13) : Color(red: 0.965, green: 0.945, blue: 0.902) }
    private var ink: Color { colorScheme == .dark ? Color(red: 0.93, green: 0.91, blue: 0.86) : Color(red: 0.169, green: 0.149, blue: 0.125) }
    private var cinnabar: Color { colorScheme == .dark ? Color(red: 0.86, green: 0.46, blue: 0.40) : Color(red: 0.604, green: 0.165, blue: 0.133) }
    private var gold: Color { colorScheme == .dark ? Color(red: 0.78, green: 0.65, blue: 0.39) : Color(red: 0.620, green: 0.471, blue: 0.184) }
    private var celadon: Color { colorScheme == .dark ? Color(red: 0.60, green: 0.80, blue: 0.77) : Color(red: 0.122, green: 0.286, blue: 0.349) }
    private var cardSurface: Color { colorScheme == .dark ? Color(red: 0.15, green: 0.20, blue: 0.18) : Color(red: 1.0, green: 0.992, blue: 0.965) }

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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                flowCard
                vitalsCard
                ecgCard
                NavigationLink { PulseKnowledgeView() } label: {
                    Label("二十八脉知识库", systemImage: "book")
                }.buttonStyle(.bordered)
                NavigationLink { ConstitutionObservationView() } label: {
                    Label("体质辨识 · 自我观察", systemImage: "leaf")
                }.buttonStyle(.bordered)
                NavigationLink { PulseArchiveView() } label: {
                    Label("完整把脉档案与趋势", systemImage: "chart.xyaxis.line")
                }.buttonStyle(.bordered)
                recordsCard
                summaryCard
                Text("手机光学脉搏不等于中医寸、关、尺切诊；体质辨识走标准化问卷。本页不作疾病诊断，信号质量不够时宁可拒测重测，不硬凑数值。")
                    .font(.footnote)
                    .foregroundStyle(ink.opacity(0.65))
            }
            .padding(20)
        }
        .foregroundStyle(ink)
        .background(paper.ignoresSafeArea())
        .navigationTitle("把脉中心")
        .toolbarBackground(paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .task { await poll() }
        .task { await tick() }
        .onChange(of: session?.phase) { _, phase in
            guard phase == .summary, let session else { return }
            do { try PulseLocalArchive.session(session, ecgClassification: ecgClass) }
            catch { status = "完整档案保存失败，旧记录未覆盖。" }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("岐黄脉诊")
                    .font(.system(.largeTitle, design: .serif).weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .foregroundStyle(ink)
                Text("手表与手机分步测量 · 样本来源与时间核对")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.7))
            }
            Spacer()
            Text("脉")
                .font(.system(.title2, design: .serif).weight(.bold))
                .foregroundStyle(.white)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityHidden(true)
                .background(cinnabar, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var flowCard: some View {
        card {
            Text("完整把脉顺序").font(.headline).foregroundStyle(celadon)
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
            } else {
                Button("开始完整把脉") { startSession() }
                    .accessibilityIdentifier("ppg-center-start")
                    .buttonStyle(.borderedProminent).tint(cinnabar)
                NavigationLink {
                    PPGCaptureView()
                } label: {
                    Label("快速把脉 · 独立 12 秒", systemImage: "waveform.path.ecg")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("ppg-center-quick-entry")
                .buttonStyle(.bordered).tint(celadon)
            }
            if let status { Text(status).font(.footnote).foregroundStyle(ink.opacity(0.7)) }
        }
    }

    private var vitalsCard: some View {
        card {
            Text("手表基线 · 逐项同步").font(.headline).foregroundStyle(celadon)
            Text("HRV、血氧和呼吸不保证可即时触发；缺失不等于正常或异常。")
                .font(.footnote).foregroundStyle(ink.opacity(0.7))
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
                        .foregroundStyle(reading?.status == .synchronized ? celadon : ink.opacity(0.7))
                    if let sample = reading?.sample {
                        Text("\(sample.sourceLabel) · \(timeText(sample.end))")
                            .font(.caption).foregroundStyle(ink.opacity(0.65))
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
                Divider().overlay(gold.opacity(0.35))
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
                    .font(.footnote).foregroundStyle(ink.opacity(0.7))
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
            pair.count == 2 ? (Date(timeIntervalSince1970: pair[0]), pair[1]) : nil
        }.sorted { $0.0 > $1.0 }
    }

    private var recordsCard: some View {
        card {
            HStack {
                Text("旧版简要脉率记录")
                    .font(.headline)
                    .foregroundStyle(celadon)
                Spacer()
                if !records.isEmpty {
                    Button("清空") {
                        UserDefaults.standard.removeObject(forKey: "pulseRecords")
                        status = "把脉记录已清空。"
                    }
                    .font(.caption)
                    .foregroundStyle(cinnabar)
                }
            }
            if records.isEmpty {
                Text("完成一次手机把脉后，结果会自动记在这里。")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.7))
            } else {
                let recent = Array(records.prefix(10))
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(recent.reversed().enumerated()), id: \.offset) { _, record in
                        VStack(spacing: 4) {
                            Text("\(Int(record.1.rounded()))")
                                .font(.caption2)
                                .foregroundStyle(ink.opacity(0.7))
                            RoundedRectangle(cornerRadius: 3)
                                .fill(cinnabar.opacity(0.75))
                                .frame(width: 18, height: max(10, record.1 - 40))
                        }
                    }
                }
                ForEach(Array(recent.enumerated()), id: \.offset) { _, record in
                    HStack {
                        Text(record.0.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote)
                            .foregroundStyle(ink.opacity(0.65))
                        Spacer()
                        Text("\(Int(record.1.rounded())) 次/分")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ink)
                    }
                }
            }
        }
    }

    private var summaryCard: some View {
        card {
            Text("同步汇总")
                .font(.headline)
                .foregroundStyle(celadon)
            Text(summaryText)
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.85))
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

    private func stepRow(_ index: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(index)")
                .font(.system(.subheadline, design: .serif).weight(.bold))
                .foregroundStyle(.white)
                .frame(width: stepSize, height: stepSize)
                .accessibilityHidden(true)
                .background(celadon, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(ink)
                Text(detail).font(.footnote).foregroundStyle(ink.opacity(0.65))
            }
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardSurface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(gold.opacity(0.45), lineWidth: 1))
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
            if session?.phase == .baseline || session?.phase == .ecg {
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
                    if !Task.isCancelled, readRequested { await refresh() }
                } else { status = "当前设备无法读取健康记录；可跳过。" }
            }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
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
