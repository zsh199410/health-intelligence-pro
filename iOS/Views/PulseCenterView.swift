import SwiftUI
import HealthKit

/// 把脉中心：中医风格完整把脉流程。
/// 顺序固定：静坐准备 → 手表现测基线（心率/HRV/血氧/呼吸）→ 手机两指把脉
/// → 手表心电图 → 同步汇总。基线与心电图实时轮询 HealthKit，
/// 按样本时间戳判定是否同一次测量，不拿旧数凑。
struct PulseCenterView: View {
    private let paper = Color(red: 0.965, green: 0.945, blue: 0.902)
    private let ink = Color(red: 0.169, green: 0.149, blue: 0.125)
    private let cinnabar = Color(red: 0.604, green: 0.165, blue: 0.133)
    private let gold = Color(red: 0.620, green: 0.471, blue: 0.184)
    private let celadon = Color(red: 0.122, green: 0.286, blue: 0.349)

    struct Vital: Identifiable {
        let id: String
        let name: String
        let unit: String
        let identifier: HKQuantityTypeIdentifier
        let scale: Double
        var value: Double?
        var recordedAt: Date?
    }

    @State private var vitals: [Vital] = [
        Vital(id: "hr", name: "心率", unit: "次/分", identifier: .heartRate, scale: 1),
        Vital(id: "hrv", name: "心率变异性 SDNN", unit: "毫秒", identifier: .heartRateVariabilitySDNN, scale: 1),
        Vital(id: "spo2", name: "血氧", unit: "%", identifier: .oxygenSaturation, scale: 100),
        Vital(id: "resp", name: "呼吸频率", unit: "次/分", identifier: .respiratoryRate, scale: 1)
    ]
    @State private var ecgRate: Double?
    @State private var ecgAt: Date?
    @State private var ecgClass: String?
    @State private var flowStartedAt: Date?
    @State private var status: String?

    private var sameSession: Bool {
        guard let start = flowStartedAt else { return false }
        let stamps = vitals.compactMap { $0.recordedAt } + [ecgAt].compactMap { $0 }
        return !stamps.isEmpty && stamps.allSatisfy { $0 >= start.addingTimeInterval(-60) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                flowCard
                vitalsCard
                ecgCard
                recordsCard
                summaryCard
                Text("手机光学脉搏不等于中医寸、关、尺切诊；体质辨识走标准化问卷。本页不作疾病诊断，信号质量不够时宁可拒测重测，不硬凑数值。")
                    .font(.footnote)
                    .foregroundStyle(ink.opacity(0.65))
            }
            .padding(20)
        }
        .background(paper.ignoresSafeArea())
        .navigationTitle("把脉中心")
        .toolbarBackground(paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.light, for: .navigationBar)
        .task { await poll() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("岐黄脉诊")
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .foregroundStyle(ink)
                Text("手表与手机同测 · 按顺序走完全程 · 立即同步出结果")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.7))
            }
            Spacer()
            Text("脉")
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(cinnabar, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private var flowCard: some View {
        card {
            Text("完整把脉顺序")
                .font(.headline)
                .foregroundStyle(celadon)
            stepRow(1, "静坐准备", "静坐 30 秒，前臂放桌上，手指保暖")
            stepRow(2, "手表现测基线", "在手表上依次测心率、HRV、血氧、呼吸频率，下方实时同步")
            stepRow(3, "手机两指把脉", "中指盖闪光灯、食指盖镜头，放好震一下自动开始")
            stepRow(4, "手表心电图", "在手表打开心电图，手指按表冠 30 秒，测完自动同步")
            stepRow(5, "汇总出结果", "三方并列对照，按时间戳判定同一次测量")
            if flowStartedAt == nil {
                Button("开始完整把脉") {
                    flowStartedAt = Date()
                    status = "流程已开始：先在手表上现测基线四项，再手机把脉，最后手表心电图。"
                }
                .buttonStyle(.borderedProminent)
                .tint(cinnabar)
            } else {
                HStack {
                    Text(sameSession ? "已同步数据均为本次流程内测量" : "等待本次流程内的新测量同步…")
                        .font(.subheadline)
                        .foregroundStyle(sameSession ? celadon : gold)
                    Spacer()
                    Button("重新开始") { flowStartedAt = Date() }
                        .font(.subheadline)
                }
            }
            if let status {
                Text(status).font(.footnote).foregroundStyle(ink.opacity(0.7))
            }
            NavigationLink {
                PPGCaptureView()
            } label: {
                Label("进入手机把脉采集", systemImage: "waveform.path.ecg")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(celadon)
        }
    }

    private var vitalsCard: some View {
        card {
            HStack {
                Text("手表基线 · 实时同步")
                    .font(.headline)
                    .foregroundStyle(celadon)
                Spacer()
                Text("每 5 秒刷新")
                    .font(.caption)
                    .foregroundStyle(ink.opacity(0.55))
            }
            ForEach(vitals) { vital in
                HStack(alignment: .firstTextBaseline) {
                    Text(vital.name).foregroundStyle(ink)
                    Spacer()
                    if let value = vital.value {
                        Text(String(format: "%.0f", value))
                            .font(.system(size: 24, weight: .semibold, design: .serif))
                            .foregroundStyle(ink)
                        Text(vital.unit).font(.caption).foregroundStyle(ink.opacity(0.6))
                    } else {
                        Text("待测").foregroundStyle(gold)
                    }
                }
                if let at = vital.recordedAt {
                    Text("测量时间 \(timeText(at))\(freshMark(at))")
                        .font(.caption)
                        .foregroundStyle(ink.opacity(0.55))
                }
                Divider().overlay(gold.opacity(0.35))
            }
        }
    }

    private var ecgCard: some View {
        card {
            Text("手表心电图 · 校准标准")
                .font(.headline)
                .foregroundStyle(celadon)
            if let ecgRate {
                HStack(alignment: .firstTextBaseline) {
                    Text("心电图平均心率").foregroundStyle(ink)
                    Spacer()
                    Text(String(format: "%.0f", ecgRate))
                        .font(.system(size: 24, weight: .semibold, design: .serif))
                        .foregroundStyle(ink)
                    Text("次/分").font(.caption).foregroundStyle(ink.opacity(0.6))
                }
                if let ecgClass {
                    Text("系统分类：\(ecgClass)").font(.subheadline).foregroundStyle(ink.opacity(0.8))
                }
                if let ecgAt {
                    Text("测量时间 \(timeText(ecgAt))\(freshMark(ecgAt))")
                        .font(.caption)
                        .foregroundStyle(ink.opacity(0.55))
                }
            } else {
                Text("暂无心电图记录。把脉后在手表做一次心电图，这里会自动同步。")
                    .font(.subheadline)
                    .foregroundStyle(ink.opacity(0.7))
            }
        }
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
                Text("把脉记录")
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
        }
    }

    private var summaryText: String {
        let hr = vitals.first { $0.id == "hr" }?.value
        var parts: [String] = []
        if let hr { parts.append("手表心率 \(Int(hr.rounded())) 次/分") }
        if let ecgRate { parts.append("心电图 \(Int(ecgRate.rounded())) 次/分") }
        if let hr, let ecgRate {
            let diff = abs(hr - ecgRate)
            parts.append(diff <= 3 ? "两者差 \(Int(diff.rounded())) 次/分，一致性好" : "两者差 \(Int(diff.rounded())) 次/分，建议静息后复测")
        }
        if parts.isEmpty { return "完成基线现测、手机把脉与手表心电图后，这里立即汇总三方结果与差值。" }
        return parts.joined(separator: "；") + "。手机把脉结果见采集页，差值超范围请复测，不强行平均。"
    }

    private func stepRow(_ index: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(index)")
                .font(.system(size: 15, weight: .bold, design: .serif))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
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
            .background(Color(red: 1.0, green: 0.992, blue: 0.965), in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(gold.opacity(0.45), lineWidth: 1))
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }

    private func freshMark(_ date: Date) -> String {
        guard let start = flowStartedAt else { return "" }
        return date >= start.addingTimeInterval(-60) ? " · 本次" : " · 非本次，请现测"
    }

    @MainActor
    private func poll() async {
        guard HKHealthStore.isHealthDataAvailable() else {
            status = "当前设备无法读取健康记录。"
            return
        }
        let store = HKHealthStore()
        var read: Set<HKObjectType> = [HKObjectType.electrocardiogramType()]
        for vital in vitals {
            if let type = HKObjectType.quantityType(forIdentifier: vital.identifier) {
                read.insert(type)
            }
        }
        try? await store.requestAuthorization(toShare: [], read: read)
        while !Task.isCancelled {
            await refresh(store: store)
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }

    @MainActor
    private func refresh(store: HKHealthStore) async {
        for index in vitals.indices {
            guard let type = HKObjectType.quantityType(forIdentifier: vitals[index].identifier) else { continue }
            if let sample = await latest(store: store, type: type) {
                let unit = unit(for: vitals[index].identifier)
                vitals[index].value = sample.quantity.doubleValue(for: unit) * vitals[index].scale
                vitals[index].recordedAt = sample.endDate
            }
        }
        if let ecg = await latestECG(store: store) {
            ecgRate = ecg.averageHeartRate?.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
            ecgAt = ecg.startDate
            ecgClass = classificationText(ecg.classification)
        }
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
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                continuation.resume(returning: samples?.first as? HKQuantitySample)
            }
            store.execute(query)
        }
    }

    private func latestECG(store: HKHealthStore) async -> HKElectrocardiogram? {
        await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
            let query = HKSampleQuery(sampleType: HKObjectType.electrocardiogramType(), predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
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
