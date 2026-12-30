import SwiftUI
import HealthKit
import Charts
import HealthCore

/// Explicit, read-only HealthKit lookup; these measurements are not estimates
/// from optical pulse or an organ-specific diagnostic score.
struct PulseAdditionalHealthView: View {
    private struct Metric: Identifiable {
        let title: String
        let identifier: HKQuantityTypeIdentifier
        let unit: HKUnit
        let suffix: String
        let scale: Double
        var id: String { identifier.rawValue }
    }
    private struct Reading {
        let value: String
        let date: Date
        let source: String
    }
    private let metrics: [Metric] = [
        .init(title: "静息心率", identifier: .restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), suffix: "次/分", scale: 1),
        .init(title: "步行平均心率", identifier: .walkingHeartRateAverage, unit: HKUnit.count().unitDivided(by: .minute()), suffix: "次/分", scale: 1),
        .init(title: "血糖", identifier: .bloodGlucose, unit: HKUnit(from: "mg/dL"), suffix: "mmol/L", scale: 1 / 18.01559),
        .init(title: "体温", identifier: .bodyTemperature, unit: .degreeCelsius(), suffix: "°C", scale: 1),
        .init(title: "体重", identifier: .bodyMass, unit: .gramUnit(with: .kilo), suffix: "kg", scale: 1),
        .init(title: "体脂率", identifier: .bodyFatPercentage, unit: .percent(), suffix: "%", scale: 100),
        .init(title: "BMI", identifier: .bodyMassIndex, unit: .count(), suffix: "kg/m²", scale: 1),
        .init(title: "去脂体重", identifier: .leanBodyMass, unit: .gramUnit(with: .kilo), suffix: "kg", scale: 1)
    ]
    @State private var selectedMetric = ""
    @State private var trends: [String: [PulseHealthTrend.Point]] = [:]
    @State private var readings: [String: Reading] = [:]
    @State private var pressure: Reading?
    @State private var sleep: Reading?
    @State private var reading = false
    @State private var refreshedAt: Date?
    @State private var message: String?
    @State private var store = HKHealthStore()

    var body: some View {
        List {
            Section {
                Button {
                    Task { await refresh() }
                } label: {
                    if reading { ProgressView().frame(maxWidth: .infinity) }
                    else { Label("读取 Apple 健康记录", systemImage: "arrow.clockwise").frame(maxWidth: .infinity) }
                }
                .disabled(reading)
                if let refreshedAt { Text("最近读取：\(refreshedAt.formatted())").font(.caption).foregroundStyle(.secondary) }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                Text("查询近 30 天，每项最多 200 条记录。数据可能来自不同设备或手动录入；不代表同时测量，不用于自动疾病判定。").font(.footnote)
            }
            Section("循环与代谢") {
                readingRow("血压（同一相关记录）", pressure)
                ForEach(Array(metrics.prefix(3))) { metric in readingRow(metric.title, readings[metric.id]) }
            }
            Section("体温与体成分") {
                ForEach(Array(metrics.dropFirst(3))) { metric in readingRow(metric.title, readings[metric.id]) }
            }
            Section("睡眠") {
                readingRow("最近一段已睡眠记录", sleep)
                Text("仅展示单段记录，不是当晚总睡眠时长；不合并不同设备的重叠样本。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("健康趋势 · 最近 30 天") {
                Picker("选择指标", selection: $selectedMetric) {
                    Text("请选择").tag("")
                    ForEach(metrics) { metric in Text(metric.title).tag(metric.id) }
                }
                if let metric = metrics.first(where: { $0.id == selectedMetric }) {
                    let points = trends[metric.id] ?? []
                    if points.isEmpty {
                        ContentUnavailableView("暂无可读取趋势", systemImage: "chart.xyaxis.line")
                    } else {
                        Chart(points) { point in
                            PointMark(x: .value("时间", point.end), y: .value(metric.title, point.value))
                                .foregroundStyle(by: .value("来源", point.source))
                        }
                        .chartYAxisLabel(metric.suffix)
                        .frame(height: 220)
                        .accessibilityLabel(metric.title + "实际记录散点图")
                        Text("\(points.count) 条记录 · 按来源区分；不插值、不自动合并不同设备。")
                            .font(.caption).foregroundStyle(.secondary)
                        DisclosureGroup("最近 10 条详情") {
                            ForEach(Array(points.suffix(10).reversed())) { point in
                                VStack(alignment: .leading, spacing: 4) {
                                    LabeledContent(point.value.formatted(.number.precision(.fractionLength(0...2))) + " " + metric.suffix, value: point.end.formatted(date: .abbreviated, time: .shortened))
                                    Text(point.source).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        ShareLink(item: trendText(metric, points: points)) {
                            Label("分享此指标实际记录", systemImage: "square.and.arrow.up")
                        }
                    }
                } else { Text("选择指标查看真实记录。").foregroundStyle(.secondary) }
            }
            Section("使用边界") {
                Text("未读取到记录可能是未授权、设备未测量或数据不在查询期内，不代表正常。App 不写入 Apple 健康，不上传本页数据。").font(.footnote)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("实际健康记录")
        .refreshable { await refresh() }
    }

    private func readingRow(_ title: String, _ item: Reading?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title, value: item?.value ?? (refreshedAt == nil ? "尚未读取" : "暂无可读取记录"))
            if let item {
                Text(item.source + " · " + item.date.formatted()).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @MainActor private func refresh() async {
        guard !reading else { return }
        guard HKHealthStore.isHealthDataAvailable() else { message = "当前设备不支持 HealthKit。"; return }
        reading = true
        defer { reading = false }
        var types = Set<HKObjectType>()
        for metric in metrics {
            if let type = HKObjectType.quantityType(forIdentifier: metric.identifier) { types.insert(type) }
        }
        if let systolic = HKObjectType.quantityType(forIdentifier: .bloodPressureSystolic) { types.insert(systolic) }
        if let diastolic = HKObjectType.quantityType(forIdentifier: .bloodPressureDiastolic) { types.insert(diastolic) }
        if let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) { types.insert(type) }
        do { try await store.requestAuthorization(toShare: [], read: types) }
        catch { message = "健康访问请求失败。请检查授权后重试。"; return }
        let now = Date()
        let cutoff = now.addingTimeInterval(-30 * 24 * 3600)
        let predicate = HKQuery.predicateForSamples(withStart: cutoff, end: now, options: [.strictStartDate, .strictEndDate])
        var next: [String: Reading] = [:]
        var nextTrends: [String: [PulseHealthTrend.Point]] = [:]
        for metric in metrics {
            guard !Task.isCancelled else { return }
            guard let type = HKObjectType.quantityType(forIdentifier: metric.identifier) else { continue }
            let samples = await recent(type, predicate: predicate).compactMap { $0 as? HKQuantitySample }
            let candidates = samples.compactMap { sample -> PulseHealthTrend.Point? in
                let value = sample.quantity.doubleValue(for: metric.unit) * metric.scale
                guard value.isFinite, value > 0 else { return nil }
                return PulseHealthTrend.Point(id: sample.uuid, start: sample.startDate, end: sample.endDate, value: value, source: label(sample))
            }
            let points = PulseHealthTrend.validated(candidates, from: cutoff, through: now)
            nextTrends[metric.id] = points
            if let sample = points.last {
                next[metric.id] = Reading(value: sample.value.formatted(.number.precision(.fractionLength(0...2))) + " " + metric.suffix, date: sample.end, source: sample.source)
            }
        }
        var nextPressure: Reading?
        if let type = HKObjectType.correlationType(forIdentifier: .bloodPressure),
           let sType = HKObjectType.quantityType(forIdentifier: .bloodPressureSystolic),
           let dType = HKObjectType.quantityType(forIdentifier: .bloodPressureDiastolic),
           let correlation = await newest(type, predicate: predicate) as? HKCorrelation,
           correlation.endDate <= now,
           let s = correlation.objects(for: sType).first as? HKQuantitySample,
           let d = correlation.objects(for: dType).first as? HKQuantitySample {
            let sys = s.quantity.doubleValue(for: .millimeterOfMercury())
            let dia = d.quantity.doubleValue(for: .millimeterOfMercury())
            if sys.isFinite, dia.isFinite, sys > 0, dia > 0,
               correlation.objects(for: sType).count == 1, correlation.objects(for: dType).count == 1 {
                nextPressure = Reading(value: "\(sys.formatted(.number.precision(.fractionLength(0))))/\(dia.formatted(.number.precision(.fractionLength(0)))) mmHg", date: correlation.endDate, source: label(correlation))
            }
        }
        var nextSleep: Reading?
        if let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            let asleep = HKQuery.predicateForCategorySamples(with: .equalTo, value: HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue)
            let stages = [HKCategoryValueSleepAnalysis.asleepCore, .asleepDeep, .asleepREM].map { HKQuery.predicateForCategorySamples(with: .equalTo, value: $0.rawValue) }
            let filter = NSCompoundPredicate(andPredicateWithSubpredicates: [predicate, NSCompoundPredicate(orPredicateWithSubpredicates: [asleep] + stages)])
            if let sample = await newest(type, predicate: filter) as? HKCategorySample, sample.endDate <= now {
                let seconds = sample.endDate.timeIntervalSince(sample.startDate)
                if seconds.isFinite, seconds > 0 {
                    nextSleep = Reading(value: (seconds / 60).formatted(.number.precision(.fractionLength(1))) + " 分钟", date: sample.endDate, source: label(sample))
                }
            }
        }
        guard !Task.isCancelled else { return }
        readings = next; trends = nextTrends; pressure = nextPressure; sleep = nextSleep; refreshedAt = Date()
        message = "已读取可访问记录。无记录时不推断健康状态。"
    }

    private func trendText(_ metric: Metric, points: [PulseHealthTrend.Point]) -> String {
        ([metric.title + " · 近30天实际记录（最多200条）"] + points.map {
            "\($0.end.formatted()) · \($0.value.formatted(.number.precision(.fractionLength(0...2)))) \(metric.suffix) · \($0.source)"
        } + ["独立来源记录，不作疾病判断。"]).joined(separator: "\n")
    }

    private func recent(_ type: HKSampleType, predicate: NSPredicate) async -> [HKSample] {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 200,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, samples, _ in
                continuation.resume(returning: samples ?? [])
            }
            store.execute(query)
        }
    }

    private func newest(_ type: HKSampleType, predicate: NSPredicate) async -> HKSample? {
        await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: 1,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, samples, _ in
                continuation.resume(returning: samples?.first)
            }
            store.execute(query)
        }
    }
    private func label(_ sample: HKSample) -> String {
        let manual = (sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool) == true
        return sample.sourceRevision.source.name + (manual ? " · 手动录入" : "")
    }
}
