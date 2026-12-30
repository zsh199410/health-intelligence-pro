import SwiftUI
import HealthCore

/// V3 Stress page (GitHub Issue #2 order: Today -> Sleep -> Recovery ->
/// Stress -> Energy -> Load -> Insights). Six states, both themes.
/// Real HealthKit data only — no fabricated values; missing data renders
/// as "—" / "暂无记录".
///
/// HealthKit has no direct stress type and Bevel's Stress Score algorithm
/// is not public, so this page is a self-developed physiological
/// load-signal estimate (see `StressCalculator`): HRV / resting heart
/// rate against the personal baseline, resting-hour heart-rate elevation,
/// and respiratory rate. It is labeled throughout as an estimate, never
/// as a stress diagnosis, an emotion judgement, or medical advice.
///
/// P0-3: the day's resting heart rate is a day-level value only — it is
/// never copied into hourly samples, and it is used only while fresh
/// (recorded within 24 hours); an expired value is not used at all.
struct StressView: View {
    @EnvironmentObject private var health: HealthViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var loader: StressDataLoader
    @State private var analysisRange: StressAnalysisRange = .month
    @State private var analysisMetricID = "hrv"

    init() {
        _loader = StateObject(wrappedValue: StressDataLoader(repository: HealthKitRepository()))
    }

    private let stressIDs = ["heartRate", "hrv", "respiratoryRate", "stepCount", "activeEnergy"]
    private let constituentIDs = ["hrv", "restingHeartRate", "heartRate", "respiratoryRate"]
    private let trendIDs = ["hrv", "restingHeartRate", "heartRate", "respiratoryRate"]

    /// Two fixed rows of two constituent cards each. Deliberately not a
    /// shared `chunked` helper: SleepView already defines one in this
    /// target, and a second identical extension would redeclare it.
    private var constituentRows: [[String]] {
        [Array(constituentIDs.prefix(2)), Array(constituentIDs.suffix(2))]
    }

    private var restingHeartRateValue: Double? {
        health.readings["restingHeartRate"]?.value
    }

    private var restingHeartRateRecordedAt: Date? {
        health.readings["restingHeartRate"]?.recordedAt
    }

    private var stressHours: [StressHourInput] {
        loader.hourlyInputs()
    }

    private var hasNoData: Bool {
        loader.hasPhysiologicalSamples == false
    }

    private var isStale: Bool {
        guard let last = health.lastRefreshedAt else { return false }
        return Date().timeIntervalSince(last) > 24 * 3600
    }

    private var failedIDs: [String] {
        let combined = Set(loader.failedIDs).union(
            Set(health.failedMetricIDs.filter { stressIDs.contains($0) })
        )
        return combined.sorted()
    }

    private var hrvSummary: BaselineSummary {
        BaselineAnalyzer.summarize(points: health.trends["hrv"] ?? [], now: .now)
    }

    private var restingSummary: BaselineSummary {
        BaselineAnalyzer.summarize(points: health.trends["restingHeartRate"] ?? [], now: .now)
    }

    private var hrvBaseline: Double? { hrvSummary.baseline }
    private var restingBaseline: Double? { restingSummary.baseline }

    private var estimate: StressEstimate {
        // The day's resting heart rate is passed separately, with its
        // recorded time: `StressCalculator` treats it as expired after
        // 24 hours and then reports insufficient data.
        StressCalculator.estimate(
            hours: stressHours, hrvBaseline: hrvBaseline, restingBaseline: restingBaseline,
            restingHeartRate: restingHeartRateValue,
            restingHeartRateRecordedAt: restingHeartRateRecordedAt, now: .now
        )
    }

    private var hourlyLevelByHour: [Date: StressLevel] {
        var result: [Date: StressLevel] = [:]
        for entry in StressCalculator.hourlyLevels(
            hours: stressHours, restingHeartRate: restingHeartRateValue,
            restingHeartRateRecordedAt: restingHeartRateRecordedAt, now: .now
        ) {
            if let level = entry.level {
                result[entry.hourStart] = level
            }
        }
        return result
    }

    private var hourInputByHour: [Date: StressHourInput] {
        Dictionary(uniqueKeysWithValues: stressHours.map { ($0.hourStart, $0) })
    }

    private var last24HourStarts: [Date] {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: now)
        guard let currentHour = calendar.date(from: components) else { return [] }
        var result: [Date] = []
        for offset in (0..<24).reversed() {
            if let hour = calendar.date(byAdding: .hour, value: -offset, to: currentHour) {
                result.append(hour)
            }
        }
        return result
    }

    private var hourFormatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH"
        return formatter
    }

    private var dataSourceText: String {
        if let loaded = loader.loadedAt {
            return "来源：Apple 健康 · 更新于 \(ChineseDateTime.time(loaded))"
        }
        if let last = health.lastRefreshedAt {
            return "来源：Apple 健康 · 更新于 \(ChineseDateTime.time(last))"
        }
        return "来源：Apple 健康"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    pageHeading
                    stateContent
                    footer
                }
                .lineSpacing(7)
                .monospacedDigit()
                .padding(.horizontal, HealthTheme.v3Margin)
                .padding(.bottom, 34)
            }
            .background(HealthTheme.v3Canvas.ignoresSafeArea())
            .navigationTitle("压力")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await health.refresh(); await loadAll() } } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("刷新健康数据").disabled(health.isLoading || loader.isLoading)
                }
            }
            .refreshable { await health.refresh(); await loadAll() }
            .task { await loadAll() }
        }
    }

    private func loadAll() async {
        for id in trendIDs {
            if let metric = HealthCatalog.byID[id] {
                await health.loadTrend(for: metric, days: 30)
            }
        }
        await health.loadSleepHistory(days: 30)
        // Build 96：负荷季节趋势要近 370 天逐日结论，每日基线再往前
        // 30 天，HRV/静息心率与睡眠扩载 400 天；既有 14 天历史、债务、
        // 速度、周历与分析页均按各自窗口切窗，口径不变。
        for id in ["hrv", "restingHeartRate"] {
            if (health.trendWindowDays[id] ?? 0) < 400,
               let metric = HealthCatalog.byID[id] {
                await health.loadTrend(for: metric, days: 400)
            }
        }
        await health.loadSleepHistory(days: 400)
        if health.hasRequestedAccess {
            await loader.load()
        }
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("压力，是身体的信号")
                .font(HealthTheme.v3TitleFont)
                .tracking(-0.8)
                .foregroundStyle(HealthTheme.v3Ink)
            Text("最近 24 小时的已有记录")
                .font(HealthTheme.v3BodyFont)
                .foregroundStyle(HealthTheme.v3Muted)
        }
        .padding(.horizontal, 2)
        .padding(.top, 9)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var stateContent: some View {
        Group {
            if loader.isLoading && hasNoData {
                V3LoadingView()
            } else if health.hasRequestedAccess == false {
                permissionCard
            } else if hasNoData && failedIDs.isEmpty {
                V3EmptyStateView(
                    title: "暂无压力相关记录",
                    detail: "佩戴手表并记录心率、心率变异性（HRV）后再刷新；检查健康授权设置。",
                    symbol: "wind"
                )
            } else if hasNoData {
                V3EmptyStateView(
                    title: "压力数据读取失败",
                    detail: "本次未能读取任何压力相关记录，请检查授权后下拉刷新重试。",
                    symbol: "exclamationmark.triangle.fill"
                )
            } else {
                if failedIDs.isEmpty == false {
                    V3ErrorBanner(failedCount: failedIDs.count)
                }
                if isStale {
                    V3StaleBanner(lastUpdated: health.lastRefreshedAt ?? .now)
                }
                hero
                trendSection
                constituentsSection
                baselineSection
                analysisSection
                stressRecoverySection
                stressPhase2Section
                stressPhase3Section
                stressPhase4Section
                stressPhase5Section
                stressPhase6Section
                stressPhase7Section
                stressPhase8Section
                stressPhase9Section
                stressPhase10Section
                stressPhase11Section
                stressPhase12Section
                stressPhase13Section
                stressPhase14Section
                stressPhase15Section
                stressPhase16Section
                stressPhase17Section
                stressPhase18Section
                stressPhase19Section
                stressPhase20Section
                stressPhase21Section
                stressPhase22Section
                stressPhase23Section
                stressPhase24Section
                stressPhase25Section
                stressPhase26Section
                stressPhase27Section
                stressPhase28Section
                stressPhase29Section
                stressPhase30Section
                stressPhase31Section
                stressPhase32Section
                stressPhase33Section
                stressPhase34Section
                stressPhase35Section
                stressPhase36Section
                stressPhase37Section
                stressPhase38Section
                stressPhase39Section
                stressPhase40Section
                activityNoteCard
                disclaimerCard
            }
        }
    }

    private var permissionCard: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 20) {
                Label("连接 Apple 健康", systemImage: "heart.text.clipboard")
                    .font(HealthTheme.v3SectionFont).tracking(-0.35)
                    .foregroundStyle(HealthTheme.v3Ink)
                Text("授权后只读心率变异性（HRV）、心率、呼吸与活动数据，用于估算生理负荷信号。未授权、没有记录或设备不支持时，都会保持空状态，不生成测试数值。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
                V3PrimaryButton(
                    title: health.isLoading ? "正在请求授权" : "授权并读取数据",
                    icon: "lock.open.fill",
                    state: health.isLoading ? .loading : .idle,
                    disabled: health.isHealthAvailable == false
                ) {
                    Task { await health.connectAndRefresh(); await loadAll() }
                }
            }
        }
    }

    private var hero: some View {
        V3Hero {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    V3Pill(title: "生理负荷信号估算", icon: "wind", tint: HealthTheme.v3StressText)
                    Spacer()
                    Text("真实记录")
                        .font(HealthTheme.v3AuxFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                }
                // At accessibility text sizes the ring stacks above the
                // level text instead of squeezing it beside the ring.
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 20) {
                        heroRing
                        heroLevelText
                    }
                } else {
                    HStack(alignment: .center, spacing: 28) {
                        heroRing
                        heroLevelText
                    }
                }
                Divider().opacity(0.22)
                Text("依据明细：哪项把结论往哪推（每项都对着实测值）")
                    .font(HealthTheme.v3BodyFont.weight(.semibold)).tracking(-0.3)
                    .foregroundStyle(HealthTheme.v3Ink)
                ForEach(estimate.drivers, id: \.self) { driver in
                    HStack(alignment: .firstTextBaseline, spacing: 11) {
                        Text("·").foregroundStyle(HealthTheme.v3Stress).accessibilityHidden(true)
                        Text(driver)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
                }
                Text(dataSourceText)
                    .padding(.top, 2)
                    .font(HealthTheme.v3AuxFont)
                    .foregroundStyle(HealthTheme.v3Muted)
                Text("圆环为数据覆盖（已读取的输入项），不是健康评分。")
                    .font(HealthTheme.v3AuxFont)
                    .foregroundStyle(HealthTheme.v3Muted)
            }
        }
    }

    private var heroRing: some View {
        StatusRing(
            progress: coverageProgress, color: HealthTheme.v3Stress,
            center: "\(estimate.coveredInputs)/\(estimate.totalInputs)", caption: "项输入", size: 148, lineWidth: 17
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("数据覆盖")
        .accessibilityValue("已读取 \(estimate.coveredInputs) 项，共 \(estimate.totalInputs) 项输入；圆环是数据覆盖，不是健康评分")
    }

    private var heroLevelText: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("当日生理负荷信号")
                .font(HealthTheme.v3SectionFont).tracking(-0.35)
                .foregroundStyle(HealthTheme.v3Ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(estimate.level.rawValue)
                .font(HealthTheme.v3HeadlineFont)
                .tracking(-0.8)
                .foregroundStyle(levelColor(estimate.level))
                .minimumScaleFactor(0.7)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text("置信度：\(estimate.confidence.rawValue)")
                .padding(.top, 2)
                .font(.subheadline)
                .foregroundStyle(HealthTheme.v3Muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var coverageProgress: Double {
        if estimate.totalInputs <= 0 { return 0 }
        return Double(estimate.coveredInputs) / Double(estimate.totalInputs)
    }

    private func levelColor(_ level: StressLevel) -> Color {
        switch level {
        case .low: return HealthTheme.v3RecoveryText
        case .moderate: return HealthTheme.v3EnergyText
        case .elevated: return HealthTheme.v3RiskText
        case .insufficient: return HealthTheme.v3Muted
        }
    }

    private func levelShortText(_ level: StressLevel) -> String {
        switch level {
        case .low: return "较低"
        case .moderate: return "中等"
        case .elevated: return "偏高"
        case .insufficient: return "不足"
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "全天趋势", subtitle: "最近 24 小时 · 每小时生理负荷信号")
            V3Card {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14),
                                         count: typeSize.isAccessibilitySize ? 4 : 6), spacing: 22) {
                    ForEach(last24HourStarts, id: \.self) { hourStart in
                        trendCell(hourStart: hourStart)
                    }
                }
            }
            Text("没有记录的小时留空，标注“无数据”，不补零、不连线。")
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
                .padding(.horizontal, 2)
        }
    }

    private func trendCell(hourStart: Date) -> some View {
        let level = hourlyLevelByHour[hourStart]
        let input = hourInputByHour[hourStart]
        let isActivityHour = input?.isActiveHour ?? false
        return VStack(spacing: 7) {
            Text(hourFormatter.string(from: hourStart) + "时")
                .font(.caption2)
                .foregroundStyle(HealthTheme.v3Muted)
            if let level {
                Text(levelShortText(level))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(levelColor(level))
            } else {
                Text("无数据")
                    .font(.caption2)
                    .foregroundStyle(HealthTheme.v3Muted)
            }
            if isActivityHour {
                Text("活动")
                    .font(.caption2)
                    .foregroundStyle(HealthTheme.v3EnergyText)
            } else {
                Text(" ")
                    .font(.caption2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18).fill(HealthTheme.v3Muted.opacity(0.18)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(HealthTheme.v3Muted.opacity(0.28), lineWidth: 0.7))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(hourFormatter.string(from: hourStart) + "时 " + (level.map { levelShortText($0) } ?? "无数据") + (isActivityHour ? " 活动" : ""))
    }

    private var constituentsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "构成指标", subtitle: "每项只在有真实值时显示数值与来源时间")
            if typeSize.isAccessibilitySize {
                VStack(spacing: 24) {
                    ForEach(constituentIDs, id: \.self) { id in
                        if let metric = HealthCatalog.byID[id] {
                            MetricCard(metric: metric, reading: health.readings[id], trendPoints: health.trends[id])
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            } else {
            VStack(spacing: 24) {
                ForEach(constituentRows, id: \.self) { row in
                    HStack(spacing: 24) {
                        ForEach(row, id: \.self) { id in
                            if let metric = HealthCatalog.byID[id] {
                                MetricCard(metric: metric, reading: health.readings[id], trendPoints: health.trends[id])
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        if row.count == 1 {
                            Spacer().frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            }
        }
    }

    private var baselineSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "个人基线对比", subtitle: "近 30 天趋势 · 至少 7 天数据才算有效基线")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    baselineRow(title: "HRV 基线", summary: hrvSummary, unit: "毫秒")
                    Divider().opacity(0.22)
                    baselineRow(title: "静息心率基线", summary: restingSummary, unit: "次/分")
                    Text("基线取最近 30 天内、除当日外至少 7 个不同日期的日中位数。不足 7 天时不作基线对比，估算置信度降为中。")
                        .font(HealthTheme.v3AuxFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                }
            }
        }
    }

    private func baselineRow(title: String, summary: BaselineSummary, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(title)
                .font(HealthTheme.v3BodyFont)
                .foregroundStyle(HealthTheme.v3Muted)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Text(baselineText(summary: summary, unit: unit))
                .font(.system(.body, design: .rounded).weight(.semibold))
                .foregroundStyle(HealthTheme.v3Ink)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func baselineText(summary: BaselineSummary, unit: String) -> String {
        guard let baseline = summary.baseline else { return "—（数据不足 7 天）" }
        let formatted = String(format: "%.1f", baseline)
        if let change = summary.percentageChange {
            let percent = Int((change * 100).rounded())
            let sign = change > 0 ? "+" : ""
            return "\(formatted) \(unit)（当日 \(sign)\(percent)%）"
        }
        return "\(formatted) \(unit)"
    }


    // MARK: - 分析区（周/月/年 · 中位数 · 分布 · 星期 · 日历 · 时段）

    private var analysisMetricName: String { analysisMetricID == "hrv" ? "HRV" : "静息心率" }
    private var analysisUnit: String { analysisMetricID == "hrv" ? "毫秒" : "次/分" }
    private var analysisLowerIsTired: Bool { analysisMetricID == "hrv" }

    private var analysisSummary: StressAnalysisSummary {
        StressAnalysis.summarize(
            points: health.trends[analysisMetricID] ?? [],
            range: analysisRange, now: Date())
    }

    private var analysisBuckets: [StressHourBucket] {
        StressAnalysis.hourBuckets(hours: stressHours)
    }

    private var analysisSection: some View {
        let summary = analysisSummary
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "压力分析", subtitle: "生理负荷信号估算的构成指标回顾 · 不是压力诊断")
            V3Card {
                VStack(alignment: .leading, spacing: 22) {
                    Picker("时间范围", selection: $analysisRange) {
                        ForEach(StressAnalysisRange.allCases, id: \.self) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("stress-analysis-range")
                    .onChange(of: analysisRange) { _, range in
                        if range == .year {
                            Task {
                                for id in ["hrv", "restingHeartRate"] {
                                    if let metric = HealthCatalog.byID[id] {
                                        await health.loadTrend(for: metric, days: 365)
                                    }
                                }
                            }
                        }
                    }
                    Picker("指标", selection: $analysisMetricID) {
                        Text("HRV").tag("hrv")
                        Text("静息心率").tag("restingHeartRate")
                    }
                    .pickerStyle(.segmented)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("stress-analysis-metric")

                    if summary.isEmpty {
                        Text("这个时间范围里没有\(analysisMetricName)记录。没有记录不代表身体状态好，只是没测或没同步。")
                            .font(HealthTheme.v3BodyFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    } else {
                        analysisMedianRow(summary)
                        analysisTrendBars(summary)
                        analysisDistributionRow(summary)
                        analysisWeekdayBlock(summary)
                        analysisCalendar(summary)
                    }
                    analysisHourBuckets
                    ShareLink(item: StressAnalysis.exportText(
                        metricName: analysisMetricName, unit: analysisUnit,
                        summary: summary, buckets: analysisBuckets,
                        lowerIsTired: analysisLowerIsTired)) {
                        Label("导出分析摘要", systemImage: "square.and.arrow.up")
                            .font(HealthTheme.v3BodyFont.weight(.semibold)).tracking(-0.3)
                    }
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("stress-analysis-export")
                    Text("估算依据：HRV、静息心率、静息时段心率与呼吸频率相对个人基线的变化；分析区只回顾这些构成指标的记录分布，不生成新的压力分数。")
                        .font(HealthTheme.v3AuxFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                }
            }
        }
    }

    private func analysisMedianRow(_ summary: StressAnalysisSummary) -> some View {
        Group {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 18) {
                analysisMedianValue(summary)
                analysisMedianSide(summary, alignment: .leading)
            }
        } else {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            analysisMedianValue(summary)
            Spacer()
            analysisMedianSide(summary, alignment: .trailing)
        }
        }
        }
        .accessibilityElement(children: .combine)
    }

    private func analysisMedianValue(_ summary: StressAnalysisSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(analysisMetricName)中位数")
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
            Text(summary.median.map { String(format: "%.0f", $0) } ?? "—")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .tracking(-0.8)
                .foregroundStyle(HealthTheme.v3Ink)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(analysisUnit)
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
        }
    }

    private func analysisMedianSide(_ summary: StressAnalysisSummary,
                                    alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text("有记录 \(summary.recordedDays) 天")
                .font(HealthTheme.v3BodyFont)
                .foregroundStyle(HealthTheme.v3Ink)
            if let low = summary.lowest, let high = summary.highest {
                Text("最低 \(String(format: "%.0f", low.value)) · 最高 \(String(format: "%.0f", high.value)) \(analysisUnit)")
                    .font(HealthTheme.v3AuxFont)
                    .foregroundStyle(HealthTheme.v3Muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func analysisTrendBars(_ summary: StressAnalysisSummary) -> some View {
        let points = (health.trends[analysisMetricID] ?? [])
            .filter { summary.recordedDates.contains(Calendar.current.startOfDay(for: $0.recordedAt)) }
            .sorted { $0.recordedAt < $1.recordedAt }
        let maxValue = max(points.map(\.value).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 7) {
            Text("趋势（有记录的日子，缺失不补零）")
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(points.suffix(60).enumerated()), id: \.offset) { _, point in
                    RoundedRectangle(cornerRadius: 10)
                        .fill(HealthTheme.v3Stress.opacity(0.92))
                        .frame(height: max(4, 82 * point.value / maxValue))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 88, alignment: .bottom)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(analysisMetricName)趋势")
            .accessibilityValue("共 \(points.count) 个记录点" + (summary.median.map { "，中位数 \(String(format: "%.0f", $0)) \(analysisUnit)" } ?? ""))
        }
    }

    private func analysisDistributionRow(_ summary: StressAnalysisSummary) -> some View {
        Group {
            if let lower = summary.lowerQuartile, let upper = summary.upperQuartile {
                Text("分布：中间一半的日子在 \(String(format: "%.0f", lower))–\(String(format: "%.0f", upper)) \(analysisUnit) 之间。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
            }
        }
    }

    private func analysisWeekdayBlock(_ summary: StressAnalysisSummary) -> some View {
        let maxMedian = max(summary.weekdays.compactMap(\.median).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 9) {
            Text("一周哪天最累（按\(analysisMetricName)星期中位数）")
                .font(HealthTheme.v3BodyFont.weight(.semibold)).tracking(-0.3)
                .foregroundStyle(HealthTheme.v3Ink)
            HStack(alignment: .bottom, spacing: 16) {
                ForEach(summary.weekdays, id: \.weekday) { day in
                    VStack(spacing: 5) {
                        if let median = day.median {
                            RoundedRectangle(cornerRadius: 11)
                                .fill(HealthTheme.v3Stress.opacity(0.92))
                                .frame(height: max(4, 68 * median / maxMedian))
                            Text(String(format: "%.0f", median))
                                .font(.caption2)
                                .foregroundStyle(HealthTheme.v3Muted)
                        } else {
                            Text("无")
                                .font(.caption2)
                                .foregroundStyle(HealthTheme.v3Muted)
                                .frame(height: 68, alignment: .bottom)
                        }
                        Text(day.name)
                            .font(.caption2)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(day.name + (day.median.map { "，\(analysisMetricName)中位数 \(String(format: "%.0f", $0)) \(analysisUnit)，\(day.recordedDays) 天记录" } ?? "，无记录"))
                }
            }
            .frame(minHeight: 104, alignment: .bottom)
            if let tired = StressAnalysis.mostTiredWeekday(summary, lowerIsTired: analysisLowerIsTired),
               let value = tired.median {
                Text("\(tired.name)相对最累：\(analysisMetricName)中位数 \(String(format: "%.0f", value)) \(analysisUnit)（\(tired.recordedDays) 天记录）。这是相对说法，不代表那天身体出了问题。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
            } else {
                Text("每个星期几至少要有 2 天记录，才能比较哪天最累；现在数据还不够。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
            }
        }
    }

    private func analysisCalendar(_ summary: StressAnalysisSummary) -> some View {
        let calendar = Calendar.current
        let now = Date()
        let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let dayCount = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let recorded = Set(summary.recordedDates)
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leadingBlanks = (firstWeekday + 5) % 7
        return VStack(alignment: .leading, spacing: 9) {
            Text("本月记录日历（有\(analysisMetricName)记录的日子打点）")
                .font(HealthTheme.v3BodyFont.weight(.semibold)).tracking(-0.3)
                .foregroundStyle(HealthTheme.v3Ink)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 7), spacing: 11) {
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(minHeight: 44).accessibilityHidden(true) }
                ForEach(1...dayCount, id: \.self) { day in
                    let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
                    VStack(spacing: 1) {
                        Text("\(day)")
                            .font(.caption2)
                            .foregroundStyle(HealthTheme.v3Muted)
                        Circle()
                            .fill(recorded.contains(date) ? HealthTheme.v3Stress : Color.clear)
                            .frame(width: 14, height: 14)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day) 日，" + (recorded.contains(date) ? "有\(analysisMetricName)记录" : "无记录"))
                }
            }
        }
    }

    private var analysisHourBuckets: some View {
        let buckets = analysisBuckets
        let maxHeartRate = max(buckets.compactMap(\.heartRateMedian).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 9) {
            Text("时段分布（最近 24 小时）")
                .font(HealthTheme.v3BodyFont.weight(.semibold)).tracking(-0.3)
                .foregroundStyle(HealthTheme.v3Ink)
            ForEach(buckets, id: \.index) { bucket in
                HStack(spacing: 11) {
                    Text(bucket.name)
                        .font(HealthTheme.v3AuxFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .frame(minWidth: 44, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    if let heartRate = bucket.heartRateMedian {
                        RoundedRectangle(cornerRadius: 15)
                            .fill(HealthTheme.v3Stress.opacity(0.35 + 0.65 * heartRate / maxHeartRate))
                            .frame(height: 30)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 15).fill(HealthTheme.v3Muted.opacity(0.20)))
                        Text("心率中位数 \(String(format: "%.0f", heartRate)) 次/分")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    } else {
                        Text("无数据")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                        Spacer()
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("颜色越深，该时段心率中位数相对越高；活动时段心率升高由活动可解释，不等于压力大。")
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
        }
    }

    // MARK: - 日夜分布 · HRV 周趋势与睡眠 · 恢复依据历史（Build 75）

    private var sleepTrendPoints: [TrendPoint] {
        health.sleepHistory
            .filter { $0.hasRecord && !$0.isAnomalous }
            .map { TrendPoint(recordedAt: $0.date, value: Double($0.asleepMinutes)) }
    }

    private var stressRecoverySection: some View {
        let dayNight = DayNightDistribution.evaluate(hours: stressHours)
        let weekly = HRVWeeklyTrend.evaluate(
            hrv: health.trends["hrv"] ?? [], sleepMinutes: sleepTrendPoints, now: Date())
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "日夜与恢复回顾",
                              subtitle: "只整理已有记录的分布与构成 · 不生成压力或恢复分数")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("压力日夜分布（最近 24 小时）", systemImage: "moon.stars")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(dayNight.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-day-night")
                    Divider().opacity(0.22)
                    Label("HRV 周趋势与睡眠", systemImage: "waveform.path.ecg")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(weekly.trendLine)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-hrv-weekly-trend")
                    Text(weekly.sleepLine)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-sleep-hrv")
                    Divider().opacity(0.22)
                    Label("恢复依据历史", systemImage: "calendar.badge.clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(history.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-history")
                    recoveryHistoryDots(history)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// 最近 14 天逐日一致性打点：颜色只区分构成结论，图例文字说明，
    /// 不把颜色读成分数；无记录日为空心。
    private func recoveryHistoryDots(_ history: RecoveryHistory.Result) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                ForEach(Array(history.days.enumerated()), id: \.offset) { _, day in
                    Circle()
                        .fill(recoveryDotColor(day.verdict))
                        .overlay(Circle().stroke(HealthTheme.v3Muted.opacity(0.52), lineWidth: 1))
                        .frame(width: 20, height: 20)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("最近14天恢复依据逐日结论")
            .accessibilityValue(history.line)
            Text("圆点从左到右为最近 14 天：橙色信号一致偏负荷，绿色一致偏轻松，灰色不一致或都在平常范围，空心无记录或依据不足。")
                .font(HealthTheme.v3AuxFont)
                .foregroundStyle(HealthTheme.v3Muted)
        }
    }

    private func recoveryDotColor(_ verdict: RecoveryComposition.Verdict?) -> Color {
        switch verdict {
        case .consistentStrain: return HealthTheme.v3EnergyText
        case .consistentEase: return HealthTheme.v3RecoveryText
        case .mixed, .allTypical: return HealthTheme.v3Muted
        case .insufficient, nil: return Color.clear
        }
    }

    // MARK: - 恢复债务 · 昼夜节律提示（Build 81）

    private var stressPhase2Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date())
        let debt = RecoveryDebt.evaluate(history: history)
        let circadian = CircadianRhythmHint.evaluate(hours: stressHours)
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "恢复债务与昼夜节律",
                              subtitle: "只数天数、只看方向 · 不是恢复分，也不是节律诊断")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("恢复债务（最近 14 天）", systemImage: "battery.50percent")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(debt.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-debt")
                    Divider().opacity(0.22)
                    Label("昼夜节律提示（最近 24 小时）", systemImage: "sun.and.horizon")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(circadian.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-circadian-hint")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 时段分布 · 恢复速度（Build 86）

    private var stressPhase3Section: some View {
        let periods = StressPeriodDistribution.evaluate(hours: stressHours)
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date())
        let speed = RecoverySpeed.evaluate(history: history)
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "时段分布与恢复速度",
                              subtitle: "只看信号出现的时间与缓过来的天数 · 不等于压力来源")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷信号时段（最近 24 小时）", systemImage: "clock.badge")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(periods.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-period-distribution")
                    Divider().opacity(0.22)
                    Label("恢复速度（最近 14 天）", systemImage: "arrow.uturn.backward.circle")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(speed.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-speed")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷周历 · 轻松日占比趋势（Build 91）

    private var stressPhase4Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 63)
        let calendar = StrainWeeklyCalendar.evaluate(days: history.days, now: Date())
        let easeTrend = EaseShareTrend.evaluate(days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷周历与轻松日占比",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷周历（最近 8 个自然周）", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(calendar.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-strain-weekly-calendar")
                    ForEach(Array(calendar.weeks.reversed().enumerated()), id: \.offset) { _, week in
                        Text(week.isCurrentWeek
                             ? "本周至今：偏负荷 \(week.strainDays) 天、偏轻松 \(week.easeDays) 天（可判断 \(week.judgedDays)/\(week.elapsedDays) 天）"
                             : "\(Self.weekStartText(week.weekStart)) 起一周：偏负荷 \(week.strainDays) 天、偏轻松 \(week.easeDays) 天（可判断 \(week.judgedDays)/7 天）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                    Divider().opacity(0.22)
                    Label("轻松日占比趋势", systemImage: "leaf")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(easeTrend.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-ease-share-trend")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private static func weekStartText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    // MARK: - 负荷季节趋势 · 恢复周历（Build 96）

    private var stressPhase5Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let seasonal = StrainSeasonalTrend.evaluate(days: history.days, now: Date())
        let recovery = RecoveryWeeklyCalendar.evaluate(days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷季节趋势与恢复周历",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷季节趋势（最近五个自然季）", systemImage: "leaf.arrow.triangle.circlepath")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(seasonal.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-strain-seasonal")
                    ForEach(Array(seasonal.seasons.reversed().enumerated()), id: \.offset) { _, season in
                        Text(season.judgedDays > 0
                             ? "\(season.isCurrentSeason ? "本季 " : "")\(season.label)：偏负荷 \(season.strainDays) 天、偏轻松 \(season.easeDays) 天（可判断 \(season.judgedDays) 天）"
                             : "\(season.isCurrentSeason ? "本季 " : "")\(season.label)：暂无可判断记录（没有记录不等于没有负荷）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                    Divider().opacity(0.22)
                    Label("恢复周历（8 个完整周）", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(recovery.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-calendar")
                    ForEach(Array(recovery.weeks.reversed().enumerated()), id: \.offset) { _, week in
                        Text(week.isCurrentWeek
                             ? "本周至今：恢复 \(week.easeDays) 天、偏负荷 \(week.strainDays) 天（可判断 \(week.judgedDays)/\(week.elapsedDays) 天）"
                             : "\(Self.weekStartText(week.weekStart)) 起一周：恢复 \(week.easeDays) 天、偏负荷 \(week.strainDays) 天（可判断 \(week.judgedDays)/7 天）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷年龄分布 · 恢复季节趋势（Build 101）

    private var stressPhase6Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let age = StrainAgeDistribution.evaluate(days: history.days, now: Date())
        let seasonal = RecoverySeasonalTrend.evaluate(days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷年龄分布与恢复季节趋势",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷年龄分布（记录距今天数）", systemImage: "clock.arrow.circlepath")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(age.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-strain-age-distribution")
                    ForEach(Array(age.buckets.enumerated()), id: \.offset) { _, bucket in
                        Text(bucket.judgedDays > 0
                             ? "\(bucket.name)：偏负荷 \(bucket.strainDays) 天、偏轻松 \(bucket.easeDays) 天（可判断 \(bucket.judgedDays) 天）"
                             : "\(bucket.name)：暂无可判断记录（没有记录不等于没有负荷）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                    Divider().opacity(0.22)
                    Label("恢复季节趋势（最近五个自然季）", systemImage: "leaf.arrow.triangle.circlepath")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(seasonal.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-seasonal")
                    ForEach(Array(seasonal.seasons.reversed().enumerated()), id: \.offset) { _, season in
                        Text(season.judgedDays > 0
                             ? "\(season.isCurrentSeason ? "本季 " : "")\(season.label)：恢复 \(season.easeDays) 天、偏负荷 \(season.strainDays) 天（可判断 \(season.judgedDays) 天）"
                             : "\(season.isCurrentSeason ? "本季 " : "")\(season.label)：暂无可判断记录（没有记录不等于没有恢复）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷周历拆分 · 恢复间隔（Build 106）

    private var stressPhase7Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let split = StrainWeekdayWeekendCalendar.evaluate(
            days: history.days, now: Date())
        let gap = RecoveryGapWeeklyCalendar.evaluate(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷周历拆分与恢复间隔",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷周历（工作日与周末拆分）", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(split.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-strain-weekday-weekend")
                    ForEach(Array(split.weeks.reversed().enumerated()), id: \.offset) { _, week in
                        Text(week.isCurrentWeek
                             ? "本周至今：工作日偏负荷 \(week.weekdayStrainDays)/\(week.weekdayJudgedDays) 天、周末偏负荷 \(week.weekendStrainDays)/\(week.weekendJudgedDays) 天（可判断 \(week.judgedDays)/\(week.elapsedDays) 天）"
                             : "\(Self.weekStartText(week.weekStart)) 起一周：工作日偏负荷 \(week.weekdayStrainDays)/\(week.weekdayJudgedDays) 天、周末偏负荷 \(week.weekendStrainDays)/\(week.weekendJudgedDays) 天（可判断 \(week.judgedDays)/7 天）")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                    Divider().opacity(0.22)
                    Label("恢复周历（恢复间隔）", systemImage: "calendar.badge.clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    Text(gap.line)
                        .font(HealthTheme.v3BodyFont)
                        .foregroundStyle(HealthTheme.v3Muted)
                        .accessibilityIdentifier("stress-recovery-gap-weekly")
                    ForEach(Array(gap.weeks.reversed().enumerated()), id: \.offset) { _, week in
                        Text(week.isCurrentWeek
                             ? "本周至今：恢复 \(week.easeDays) 天、偏负荷 \(week.strainDays) 天（可判断 \(week.judgedDays)/\(week.elapsedDays) 天）"
                             : "\(Self.weekStartText(week.weekStart)) 起一周：恢复 \(week.easeDays) 天、偏负荷 \(week.strainDays) 天（可判断 \(week.judgedDays)/7 天）\(week.easeDays == 0 ? "，这一周没有恢复日" : "")")
                            .font(HealthTheme.v3AuxFont)
                            .foregroundStyle(HealthTheme.v3Muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷月历 · 恢复月历（Build 111）

    private var stressPhase8Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase8.strainMonthlyCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase8.recoveryMonthlyCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷月历与恢复月历",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷月历", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-monthly-calendar")
                    Divider().opacity(0.22)
                    Label("恢复月历", systemImage: "calendar.badge.clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-monthly-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷季度 · 恢复季度（Build 116）

    private var stressPhase9Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase9.strainQuarterlyCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase9.recoveryQuarterlyCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷季度与恢复季度",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷季度", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-quarterly-calendar")
                    Divider().opacity(0.22)
                    Label("恢复季度", systemImage: "calendar.badge.clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-quarterly-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷年度 · 恢复年度（Build 121）

    private var stressPhase10Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase10.strainAnnualCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase10.recoveryAnnualCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷年度与恢复年度",
                              subtitle: "只数逐日结论的天数 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷年度", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-annual-calendar")
                    Divider().opacity(0.22)
                    Label("恢复年度", systemImage: "calendar.badge.clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-annual-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷时段 · 恢复时段（Build 126）

    private var stressPhase11Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase11.strainDaypartCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase11.recoveryDaypartCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷时段与恢复时段",
                              subtitle: "逐日结论无时刻信息时暂不能判断时段 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷时段", systemImage: "clock")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-daypart-calendar")
                    Divider().opacity(0.22)
                    Label("恢复时段", systemImage: "clock.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-daypart-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷工作日周末 · 恢复工作日周末（Build 131）

    private var stressPhase12Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase12.strainDayKindCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase12.recoveryDayKindCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的工作日周末",
                              subtitle: "只按星期几分，节假日与调休不识别 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷工作日周末", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-weekday-weekend-calendar")
                    Divider().opacity(0.22)
                    Label("恢复工作日周末", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-weekday-weekend-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷星期几 · 恢复星期几（Build 136）

    private var stressPhase13Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase13.strainWeekdayCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase13.recoveryWeekdayCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的星期几",
                              subtitle: "周一至周日逐天列，只按星期几分，节假日与调休不识别 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷星期几", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-weekday-calendar")
                    Divider().opacity(0.22)
                    Label("恢复星期几", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-weekday-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷月份 · 恢复月份（Build 141）

    private var stressPhase14Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase14.strainMonthCalendar(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase14.recoveryMonthCalendar(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的月份",
                              subtitle: "近 365 个完整日按一月至十二月列，不同年份的同一个月合并 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷月份", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-month-calendar")
                    Divider().opacity(0.22)
                    Label("恢复月份", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-month-calendar")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近30天对照 · 恢复近30天对照（Build 146）

    private var stressPhase15Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase15.strainRolling30(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase15.recoveryRolling30(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近30天对照",
                              subtitle: "近30个完整日与此前30个完整日滚动对照，今天不进窗口 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近30天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling30")
                    Divider().opacity(0.22)
                    Label("恢复近30天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling30")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近7天对照 · 恢复近7天对照（Build 151）

    private var stressPhase16Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase16.strainRolling7(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase16.recoveryRolling7(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近7天对照",
                              subtitle: "近7个完整日与此前7个完整日滚动对照，今天不进窗口 · 每段只有7天，占比更易被单日结论左右 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近7天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling7")
                    Divider().opacity(0.22)
                    Label("恢复近7天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling7")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近14天对照 · 恢复近14天对照（Build 156）

    private var stressPhase17Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase17.strainRolling14(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase17.recoveryRolling14(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近14天对照",
                              subtitle: "近14个完整日与此前14个完整日滚动对照，今天不进窗口 · 14天窗比7天稍稳、比30天更贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近14天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling14")
                    Divider().opacity(0.22)
                    Label("恢复近14天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling14")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近21天对照 · 恢复近21天对照（Build 161）

    private var stressPhase18Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase18.strainRolling21(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase18.recoveryRolling21(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近21天对照",
                              subtitle: "近21个完整日与此前21个完整日滚动对照，今天不进窗口 · 21天窗比14天稍稳、比30天更贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近21天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling21")
                    Divider().opacity(0.22)
                    Label("恢复近21天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling21")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近28天对照 · 恢复近28天对照（Build 166）

    private var stressPhase19Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase19.strainRolling28(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase19.recoveryRolling28(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近28天对照",
                              subtitle: "近28个完整日与此前28个完整日滚动对照，今天不进窗口 · 28天窗约四周、比21天稍稳、比30天略贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近28天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling28")
                    Divider().opacity(0.22)
                    Label("恢复近28天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling28")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近35天对照 · 恢复近35天对照（Build 171）

    private var stressPhase20Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase20.strainRolling35(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase20.recoveryRolling35(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近35天对照",
                              subtitle: "近35个完整日与此前35个完整日滚动对照，今天不进窗口 · 35天窗约五周、比28天稍稳、比30天记录更多但略不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近35天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling35")
                    Divider().opacity(0.22)
                    Label("恢复近35天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling35")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近42天对照 · 恢复近42天对照（Build 176）

    private var stressPhase21Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase21.strainRolling42(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase21.recoveryRolling42(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近42天对照",
                              subtitle: "近42个完整日与此前42个完整日滚动对照，今天不进窗口 · 42天窗约六周、比35天稍稳、比30天记录更多但略不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近42天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling42")
                    Divider().opacity(0.22)
                    Label("恢复近42天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling42")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近49天对照 · 恢复近49天对照（Build 181）

    private var stressPhase22Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase22.strainRolling49(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase22.recoveryRolling49(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近49天对照",
                              subtitle: "近49个完整日与此前49个完整日滚动对照，今天不进窗口 · 49天窗约七周、比42天稍稳、比30天记录更多但略不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近49天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling49")
                    Divider().opacity(0.22)
                    Label("恢复近49天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling49")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近56天对照 · 恢复近56天对照（Build 186）

    private var stressPhase23Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase23.strainRolling56(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase23.recoveryRolling56(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近56天对照",
                              subtitle: "近56个完整日与此前56个完整日滚动对照，今天不进窗口 · 56天窗约八周、比49天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近56天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling56")
                    Divider().opacity(0.22)
                    Label("恢复近56天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling56")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近63天对照 · 恢复近63天对照（Build 191）

    private var stressPhase24Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase24.strainRolling63(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase24.recoveryRolling63(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近63天对照",
                              subtitle: "近63个完整日与此前63个完整日滚动对照，今天不进窗口 · 63天窗约九周、比56天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近63天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling63")
                    Divider().opacity(0.22)
                    Label("恢复近63天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling63")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 负荷近70天对照 · 恢复近70天对照（Build 196）

    private var stressPhase25Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let strain = StressDeepeningPhase25.strainRolling70(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase25.recoveryRolling70(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "负荷与恢复的近70天对照",
                              subtitle: "近70个完整日与此前70个完整日滚动对照，今天不进窗口 · 70天窗约十周、比63天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("负荷近70天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(strain.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-strain-rolling70")
                    Divider().opacity(0.22)
                    Label("恢复近70天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling70")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近77天对照 · 恢复近77天对照（Build 201）

    private var stressPhase26Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase26.distributionRolling77(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase26.recoveryRolling77(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近77天对照",
                              subtitle: "近77个完整日与此前77个完整日滚动对照，今天不进窗口 · 77天窗约十一周、比70天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近77天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling77")
                    Divider().opacity(0.22)
                    Label("恢复近77天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling77")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近84天对照 · 恢复近84天对照（Build 206）

    private var stressPhase27Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase27.distributionRolling84(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase27.recoveryRolling84(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近84天对照",
                              subtitle: "近84个完整日与此前84个完整日滚动对照，今天不进窗口 · 84天窗约十二周、比77天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近84天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling84")
                    Divider().opacity(0.22)
                    Label("恢复近84天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling84")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近91天对照 · 恢复近91天对照（Build 211）

    private var stressPhase28Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase28.distributionRolling91(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase28.recoveryRolling91(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近91天对照",
                              subtitle: "近91个完整日与此前91个完整日滚动对照，今天不进窗口 · 91天窗约十三周、比84天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近91天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling91")
                    Divider().opacity(0.22)
                    Label("恢复近91天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling91")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近98天对照 · 恢复近98天对照（Build 216）

    private var stressPhase29Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase29.distributionRolling98(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase29.recoveryRolling98(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近98天对照",
                              subtitle: "近98个完整日与此前98个完整日滚动对照，今天不进窗口 · 98天窗约十四周、比91天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近98天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling98")
                    Divider().opacity(0.22)
                    Label("恢复近98天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling98")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近105天对照 · 恢复近105天对照（Build 221）

    private var stressPhase30Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase30.distributionRolling105(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase30.recoveryRolling105(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近105天对照",
                              subtitle: "近105个完整日与此前105个完整日滚动对照，今天不进窗口 · 105天窗约十五周、比98天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近105天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling105")
                    Divider().opacity(0.22)
                    Label("恢复近105天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling105")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近112天对照 · 恢复近112天对照（Build 226）

    private var stressPhase31Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase31.distributionRolling112(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase31.recoveryRolling112(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近112天对照",
                              subtitle: "近112个完整日与此前112个完整日滚动对照，今天不进窗口 · 112天窗约十六周、比105天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近112天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling112")
                    Divider().opacity(0.22)
                    Label("恢复近112天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling112")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近119天对照 · 恢复近119天对照（Build 231）

    private var stressPhase32Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase32.distributionRolling119(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase32.recoveryRolling119(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近119天对照",
                              subtitle: "近119个完整日与此前119个完整日滚动对照，今天不进窗口 · 119天窗约十七周、比112天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近119天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling119")
                    Divider().opacity(0.22)
                    Label("恢复近119天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling119")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近126天对照 · 恢复近126天对照（Build 236）

    private var stressPhase33Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase33.distributionRolling126(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase33.recoveryRolling126(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近126天对照",
                              subtitle: "近126个完整日与此前126个完整日滚动对照，今天不进窗口 · 126天窗约十八周、比119天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近126天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling126")
                    Divider().opacity(0.22)
                    Label("恢复近126天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling126")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近133天对照 · 恢复近133天对照（Build 241）

    private var stressPhase34Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase34.distributionRolling133(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase34.recoveryRolling133(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近133天对照",
                              subtitle: "近133个完整日与此前133个完整日滚动对照，今天不进窗口 · 133天窗约十九周、比126天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近133天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling133")
                    Divider().opacity(0.22)
                    Label("恢复近133天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling133")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近140天对照 · 恢复近140天对照（Build 246）

    private var stressPhase35Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase35.distributionRolling140(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase35.recoveryRolling140(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近140天对照",
                              subtitle: "近140个完整日与此前140个完整日滚动对照，今天不进窗口 · 140天窗约二十周、比133天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近140天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling140")
                    Divider().opacity(0.22)
                    Label("恢复近140天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling140")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近147天对照 · 恢复近147天对照（Build 251）

    private var stressPhase36Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase36.distributionRolling147(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase36.recoveryRolling147(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近147天对照",
                              subtitle: "近147个完整日与此前147个完整日滚动对照，今天不进窗口 · 147天窗约二十一周、比140天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近147天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling147")
                    Divider().opacity(0.22)
                    Label("恢复近147天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling147")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近154天对照 · 恢复近154天对照（Build 256）

    private var stressPhase37Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase37.distributionRolling154(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase37.recoveryRolling154(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近154天对照",
                              subtitle: "近154个完整日与此前154个完整日滚动对照，今天不进窗口 · 154天窗约二十二周、比147天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近154天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling154")
                    Divider().opacity(0.22)
                    Label("恢复近154天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling154")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近161天对照 · 恢复近161天对照（Build 261）

    private var stressPhase38Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase38.distributionRolling161(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase38.recoveryRolling161(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近161天对照",
                              subtitle: "近161个完整日与此前161个完整日滚动对照，今天不进窗口 · 161天窗约二十三周、比154天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近161天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling161")
                    Divider().opacity(0.22)
                    Label("恢复近161天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling161")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近168天对照 · 恢复近168天对照（Build 266）

    private var stressPhase39Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase39.distributionRolling168(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase39.recoveryRolling168(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 18) {
            V3SectionHeadline(title: "分布与恢复的近168天对照",
                              subtitle: "近168个完整日与此前168个完整日滚动对照，今天不进窗口 · 168天窗约二十四周、比161天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 20) {
                    Label("分布近168天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling168")
                    Divider().opacity(0.22)
                    Label("恢复近168天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.35)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling168")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - 分布近175天对照 · 恢复近175天对照（Build 271）

    private var stressPhase40Section: some View {
        let history = RecoveryHistory.evaluate(
            hrvSDNN: health.trends["hrv"] ?? [],
            restingHeartRate: health.trends["restingHeartRate"] ?? [],
            sleepMinutes: sleepTrendPoints, now: Date(), days: 370)
        let distribution = StressDeepeningPhase40.distributionRolling175(
            days: history.days, now: Date())
        let recovery = StressDeepeningPhase40.recoveryRolling175(
            days: history.days, now: Date())
        return VStack(alignment: .leading, spacing: 17) {
            V3SectionHeadline(title: "分布与恢复的近175天对照",
                              subtitle: "近175个完整日与此前175个完整日滚动对照，今天不进窗口 · 175天窗约二十五周、比168天稍稳、比30天记录更多但更不贴近最近 · 不是压力分，也不是恢复分")
            V3Card {
                VStack(alignment: .leading, spacing: 19) {
                    Label("分布近175天对照", systemImage: "calendar")
                        .font(HealthTheme.v3SectionFont).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(distribution.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.2)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-distribution-rolling175")
                    Divider().opacity(0.26)
                    Label("恢复近175天对照", systemImage: "calendar.badge.checkmark")
                        .font(HealthTheme.v3SectionFont).tracking(-0.3)
                        .foregroundStyle(HealthTheme.v3Ink)
                    ForEach(Array(recovery.textLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(HealthTheme.v3AuxFont.weight(.semibold)).tracking(-0.2)
                            .foregroundStyle(HealthTheme.v3Ink)
                    }
                    .accessibilityIdentifier("stress-recovery-rolling175")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var activityNoteCard: some View {
        V3Card {
            VStack(alignment: .leading, spacing: 18) {
                Label("活动与静息的区分", systemImage: "figure.walk")
                    .font(HealthTheme.v3SectionFont).tracking(-0.35)
                    .foregroundStyle(HealthTheme.v3Ink)
                Text("静息时段指该小时步数与活动能量均有记录、且步数少于 100 步、活动能量少于 20 千卡。静息时段心率高于静息心率 15 次/分以上时计入负荷信号；活动时段的心率升高由活动可解释，不计入负荷信号，并在趋势中标注“活动”。步数或能量没有记录的小时不判定为静息，也不判定为活动。")
                    .font(HealthTheme.v3BodyFont)
                    .foregroundStyle(HealthTheme.v3Muted)
            }
        }
    }

    private var disclaimerCard: some View {
        V3Card {
            Label("阈值来自公开研究启发式，未经临床验证；结果为生理信号估算，不是压力诊断、情绪判断或医疗建议。出现持续不适请咨询专业人员。", systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(HealthTheme.v3Muted)
        }
    }

    private var footer: some View {
        Text("本产品用于健康记录与趋势理解，不提供急救监护或疾病诊断。出现胸痛、严重呼吸困难等症状，应立即寻求急救。")
            .font(.footnote)
            .foregroundStyle(HealthTheme.v3Muted)
    }
}
