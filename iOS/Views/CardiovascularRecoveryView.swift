import SwiftUI
import Charts
import HealthCore

/// Observational dashboard. Uses existing, recorded HealthKit measurements.
/// No composite recovery score or implied diagnosis is generated.
struct CardiovascularRecoveryView: View {
    @EnvironmentObject private var health: HealthViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedDays = 30

    private let metricIDs = CardiovascularRecoveryCoverage.metricIDs
    private let ranges = [7, 30, 90]

    private var recovery: MetricReading? {
        CardiovascularRecoveryCoverage.oneMinuteRecovery(in: health.readings)
    }

    private var availableIDs: [String] {
        CardiovascularRecoveryCoverage.availableMetricIDs(in: health.readings)
    }

    /// The single entry point for trend data: `TrendChartDisplay` drops
    /// future samples, splits the window into gap-free runs, and pins the
    /// displayed window to the one actually loaded (see `MetricDetailView`).
    private var trendDisplay: TrendChartDisplay {
        TrendChartDisplay(points: health.trends["heartRateRecoveryOneMinute"] ?? [],
                          selectedDays: selectedDays,
                          loadedWindowDays: health.trendWindowDays["heartRateRecoveryOneMinute"],
                          loadFailed: health.trendFailedMetricIDs.contains("heartRateRecoveryOneMinute"),
                          isLoading: health.trendLoadingMetricIDs.contains("heartRateRecoveryOneMinute"))
    }
    private var trendRuns: [[TrendPoint]] { trendDisplay.runs }
    private var trendPoints: [TrendPoint] { trendDisplay.points }
    private var isTrendStale: Bool { trendDisplay.isStale }
    private var isTrendLoading: Bool { trendDisplay.isLoading }
    private var displayedDays: Int { trendDisplay.displayedDays }
    /// Build 30: explicit label while a new range is loading. When old
    /// points are still on screen, the label names both windows so the old
    /// window is never presented as the requested one.
    private var loadingNotice: String? {
        guard isTrendLoading, !trendPoints.isEmpty else { return nil }
        if displayedDays == selectedDays {
            return "正在加载近\(selectedDays)天趋势…"
        }
        return "正在加载近\(selectedDays)天趋势，当前显示之前加载的近\(displayedDays)天数据。"
    }
    /// Stale notice, shown only when this load failed and older points exist.
    /// It carries the old window and the last recorded date.
    private var staleNotice: String? {
        guard isTrendStale, let lastDate = trendDisplay.lastDate else { return nil }
        let last = lastDate.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN")))
        if displayedDays == selectedDays {
            return "本次刷新失败，显示的是之前加载的近\(displayedDays)天数据，最后记录\(last)。"
        }
        return "本次刷新失败，显示的是之前加载的近\(displayedDays)天数据，最后记录\(last)；当前选择的近\(selectedDays)天未能加载。"
    }

    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HealthCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HealthPill(title: "历史实测 · 非诊断", icon: "heart.text.clipboard.fill", tint: HealthTheme.coral)
                        Text("运动后一分钟心率恢复")
                            .font(.headline).foregroundStyle(HealthTheme.ink)
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            if let recovery, let metric = HealthCatalog.byID["heartRateRecoveryOneMinute"] {
                                Text(metric.display(recovery.value))
                                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                    .foregroundStyle(HealthTheme.ink)
                                Text(metric.unitText)
                                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                            } else {
                                Text("—")
                                    .font(.largeTitle.bold()).foregroundStyle(HealthTheme.ink)
                                Text("暂无可用记录")
                                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                            }
                        }
                        if let recovery {
                            LabeledContent("测量时间", value: ChineseDateTime.full(recovery.recordedAt))
                            LabeledContent("来源", value: recovery.source.isEmpty ? "Apple 健康" : "Apple 健康 · \(recovery.source)")
                        } else {
                            Text("没有记录不等于恢复能力差；可能未测量、未授权或设备不支持。")
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                        }
                        Text("此数值反映一次已记录的运动后心率变化，不等于心率变异性（HRV）或心肺适能（VO₂max），也不能独立判断心脏疾病。")
                            .font(.footnote).foregroundStyle(HealthTheme.muted)
                    }
                }
                SectionHeadline(title: "历史变化", subtitle: "按自然日汇总，不把旧记录当作实时数据")
                HealthCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Picker("查看时间范围", selection: $selectedDays) {
                            ForEach(ranges, id: \.self) { days in
                                Text("\(days) 天").tag(days)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityLabel("心率恢复趋势时间范围")
                        if let loadingNotice {
                            Text(loadingNotice)
                                .font(.footnote).foregroundStyle(HealthTheme.muted)
                        }
                        if !isTrendLoading, let staleNotice {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("过期数据", systemImage: "exclamationmark.triangle")
                                    .font(.subheadline.bold()).foregroundStyle(HealthTheme.amber)
                                Text(staleNotice)
                                    .font(.footnote).foregroundStyle(HealthTheme.muted)
                                if let metric = HealthCatalog.byID["heartRateRecoveryOneMinute"] {
                                    Button("重新加载") {
                                        Task { await health.loadTrend(for: metric, days: selectedDays) }
                                    }
                                    .font(.footnote.bold())
                                }
                            }
                        }
                        if isTrendLoading, trendPoints.isEmpty {
                            ProgressView("正在加载趋势")
                                .frame(minHeight: 160)
                        } else if trendPoints.isEmpty {
                            EmptyHealthState(title: "暂无可显示的趋势",
                                             detail: "可能没有本时段记录，也可能读取失败、未授权或设备不支持；请在 Apple 健康核查。",
                                             symbol: "chart.xyaxis.line")
                                .frame(minHeight: 160)
                        } else {
                            Chart {
                                ForEach(Array(trendRuns.enumerated()), id: \.offset) { index, run in
                                    ForEach(run) { point in
                                        LineMark(x: .value("日期", point.recordedAt),
                                                 y: .value("一分钟心率恢复", point.value),
                                                 series: .value("连续记录", index))
                                            .interpolationMethod(.linear)
                                            .foregroundStyle(HealthTheme.coral)
                                        PointMark(x: .value("日期", point.recordedAt),
                                                  y: .value("一分钟心率恢复", point.value))
                                            .foregroundStyle(HealthTheme.coral)
                                    }
                                }
                            }
                            .frame(height: 212)
                            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                            .accessibilityHidden(true)
                            Text("最近的趋势记录")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(HealthTheme.ink)
                            ForEach(trendPoints.suffix(5)) { point in
                                LabeledContent(point.recordedAt.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN"))),
                                               value: String(format: "%.1f 次/分", point.value))
                            }
                        }
                        Text("不同运动强度、结束后静止状态及设备来源会影响可比性；图表仅用于观察变化。")
                            .font(.footnote).foregroundStyle(HealthTheme.muted)
                    }
                }
                SectionHeadline(title: "互补指标", subtitle: "指标各自独立，不能简单相加为一个恢复分数")
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(metricIDs.filter { $0 != "heartRateRecoveryOneMinute" }, id: \.self) { id in
                        if let metric = HealthCatalog.byID[id] {
                            NavigationLink {
                                MetricDetailView(metric: metric)
                            } label: {
                                MetricTile(metric: metric, reading: health.readings[id])
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                HealthCard {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("数据覆盖", systemImage: "checkmark.shield")
                            .font(.headline).foregroundStyle(HealthTheme.ink)
                        Text("\(availableIDs.count) / \(metricIDs.count) 项指标有记录")
                            .font(.subheadline.weight(.medium)).foregroundStyle(HealthTheme.ink)
                        Text("覆盖数量只表示数据是否存在，不代表身体状况优劣。数据时间和来源请逐项查看。")
                            .font(.footnote).foregroundStyle(HealthTheme.muted)
                    }
                }
                Text("本页面不是医疗诊断、风险预测或临床运动试验。出现胸痛、呼吸困难、晕厥等症状时，不应依赖本页面数值排除疾病。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
            .padding(18)
        }
        .background(HealthTheme.canvas.ignoresSafeArea())
        .navigationTitle("心血管恢复")
        .task(id: selectedDays) {
            if let metric = HealthCatalog.byID["heartRateRecoveryOneMinute"] {
                await health.loadTrend(for: metric, days: selectedDays)
            }
        }
        .accessibilityIdentifier("cardiovascular-recovery-screen")
    }
}
