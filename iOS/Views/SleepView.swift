import SwiftUI
import Charts
import HealthCore

struct SleepView: View {
    @EnvironmentObject private var health: HealthViewModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var plotHeight = 188.0
    @ScaledMetric(relativeTo: .body) private var heartChartHeight = 160.0
    @ScaledMetric(relativeTo: .body) private var historyChartHeight = 230.0
    @ScaledMetric(relativeTo: .body) private var calendarCellHeight = 46.0
    @State private var sleepTargetMinutes: Double = 480
    @State private var hasSleepTarget = false
    /// Build 76：月历月份偏移，0=本月，最多往回 5 个月。
    @State private var calendarMonthOffset = 0
    private let dayStyle = Date.FormatStyle.dateTime.month().day().weekday(.abbreviated).locale(Locale(identifier: "zh_CN"))
    private let stages: [SleepStage] = [.awake, .rem, .core, .deep, .unspecified]
    private let dateStyle = Date.FormatStyle.dateTime.month().day().hour().minute().locale(Locale(identifier: "zh_CN"))

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    HStack(alignment: .center, spacing: 16) {
                        Image(systemName: "moon.zzz.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(HealthTheme.sleep)
                            .frame(width: 58, height: 58)
                            .background(HealthTheme.sleep.opacity(0.24),
                                        in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous)
                                .strokeBorder(HealthTheme.sleep.opacity(0.30), lineWidth: 1))
                            .accessibilityHidden(true)
                        Text("睡眠，是身体的修复时间")
                            .font(.system(.title2, design: .rounded).weight(.bold)).tracking(-0.6).foregroundStyle(HealthTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let summary = health.sleep, let window = health.sleepWindow {
                        HealthCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("最近一夜主睡眠")
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                                Text("\(summary.totalAsleepMinutes / 60) 小时 \(summary.totalAsleepMinutes % 60) 分钟")
                                    .font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                                    .tracking(-0.8)
                                    .foregroundStyle(HealthTheme.ink)
                                    .lineLimit(2).minimumScaleFactor(0.7)
                                    .fixedSize(horizontal: false, vertical: true)
                                Label("\(window.lowerBound.formatted(dateStyle)) 至 \(window.upperBound.formatted(dateStyle))",
                                      systemImage: "moon.stars")
                                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let nap = health.napSleep, let napWindow = health.napWindow {
                                    Label("午睡 \(nap.totalAsleepMinutes) 分钟 · \(napWindow.lowerBound.formatted(dateStyle)) 至 \(napWindow.upperBound.formatted(dateStyle))（不计入主睡眠）",
                                          systemImage: "sun.max")
                                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                        HealthCard {
                            VStack(alignment: .leading, spacing: 18) {
                                Text("睡眠分期").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                                Chart(health.sleepSegments, id: \.start) { segment in
                                    BarMark(
                                        xStart: .value("开始", segment.start),
                                        xEnd: .value("结束", segment.end),
                                        y: .value("分期", segment.stage.displayName)
                                    )
                                    .foregroundStyle(HealthTheme.stageColor(segment.stage))
                                    .cornerRadius(9)
                                    .accessibilityLabel(segment.stage.displayName)
                                    .accessibilityValue("\(segment.start.formatted(dateStyle)) 至 \(segment.end.formatted(dateStyle))")
                                }
                                .chartXScale(domain: window)
                                .chartYScale(domain: stages.map(\.displayName))
                                .chartXAxis {
                                    AxisMarks(values: [window.lowerBound, window.upperBound]) {
                                        AxisValueLabel(format: .dateTime.hour().minute().locale(Locale(identifier: "zh_CN")))
                                    }
                                }
                                .frame(height: plotHeight)
                                VStack(alignment: .leading, spacing: 12) {
                                    ForEach(stages, id: \.self) { stage in
                                        HStack(spacing: 12) {
                                            Circle().fill(HealthTheme.stageColor(stage))
                                                .frame(width: 15, height: 15)
                                                .accessibilityHidden(true)
                                            Text(stage.displayName).font(.subheadline)
                                            Spacer()
                                            Text("\(summary.minutesByStage[stage] ?? 0) 分钟")
                                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                                                .foregroundStyle(HealthTheme.ink)
                                        }
                                        .accessibilityElement(children: .combine)
                                    }
                                }
                                Text("空白时段缺少分期记录。重叠区间只计算一次，多来源分期冲突可能影响结果。")
                                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                            }
                        }
                        stageShareSection(summary)
                        referenceScoreSection(summary)
                        sleepDebtSection
                        Text("夜间生命体征").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 18) {
                            ForEach(["oxygenSaturation", "respiratoryRate", "sleepingWristTemperature", "appleSleepingBreathingDisturbances"], id: \.self) { id in
                                if let metric = HealthCatalog.byID[id] {
                                    NavigationLink {
                                        NightReadingDetail(metric: metric)
                                    } label: {
                                        MetricTile(metric: metric, reading: health.nightReadings[id],
                                                   emptyText: health.failedNightMetricIDs.contains(id) ? "读取失败" : "无夜间记录")
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        vitalsRangeSection
                        sleepHeartRateSection(window)
                    } else {
                        sleepStatus
                    }
                    sleepHistorySection
                    sleepRegularitySection
                    sleepRegularity30Section
                    regularityTrendSection
                    stageStabilitySection
                    weekendCatchUpSection
                    bedtimeRegularitySection
                    sleepEfficiencySection
                    wakeRegularitySection
                    napPatternSection
                    seasonalDurationSection
                    efficiencyCalendarSection
                    durationAgeSection
                    seasonalEfficiencySection
                    durationWeeklySection
                    efficiencyWeeklySplitSection
                    durationMonthlySection
                    efficiencyMonthlySplitSection
                    durationQuarterlySection
                    efficiencyQuarterlySplitSection
                    durationAnnualSection
                    efficiencyAnnualSplitSection
                    onsetDaypartSection
                    wakeDaypartSection
                    durationWeekdayWeekendSection
                    efficiencyWeekdayWeekendSection
                    durationWeekdaySection
                    efficiencyWeekdaySection
                    durationMonthSection
                    efficiencyMonthSection
                    durationRolling30Section
                    efficiencyRolling30Section
                    durationRolling7Section
                    efficiencyRolling7Section
                    durationRolling14Section
                    efficiencyRolling14Section
                    durationRolling21Section
                    efficiencyRolling21Section
                    durationRolling28Section
                    efficiencyRolling28Section
                    durationRolling35Section
                    efficiencyRolling35Section
                    durationRolling42Section
                    efficiencyRolling42Section
                    durationRolling49Section
                    efficiencyRolling49Section
                    durationRolling56Section
                    efficiencyRolling56Section
                    durationRolling63Section
                    efficiencyRolling63Section
                    durationRolling70Section
                    efficiencyRolling70Section
                    durationRolling77Section
                    deepRolling77Section
                    durationRolling84Section
                    deepRolling84Section
                    durationRolling91Section
                    deepRolling91Section
                    durationRolling98Section
                    deepRolling98Section
                    durationRolling105Section
                    deepRolling105Section
                    durationRolling112Section
                    deepRolling112Section
                    durationRolling119Section
                    deepRolling119Section
                    durationRolling126Section
                    deepRolling126Section
                    durationRolling133Section
                    deepRolling133Section
                    durationRolling140Section
                    deepRolling140Section
                    durationRolling147Section
                    deepRolling147Section
                    durationRolling154Section
                    deepRolling154Section
                    durationRolling161Section
                    deepRolling161Section
                    durationRolling168Section
                    deepRolling168Section
                    durationRolling175Section
                    deepRolling175Section
                    activityWeeklySection
                    vitalsTrendSection
                    sleepCalendarSection
                    sleepGoalSection
                    NavigationLink("近七日睡眠时间规律") {
                        SleepTimingVariationView()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                    .lineSpacing(7)
                    .monospacedDigit()
                    .padding(.horizontal, HealthTheme.pageMargin)
                    .padding(.top, 22)
            }
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .background(HealthTheme.canvas.ignoresSafeArea())
            .navigationTitle("睡眠健康")
            .task {
                for id in ["heartRate", "oxygenSaturation", "respiratoryRate", "sleepingWristTemperature", "stepCount"] {
                    if let metric = HealthCatalog.byID[id], health.trends[id] == nil {
                        await health.loadTrend(for: metric)
                    }
                }
                await health.loadSleepHistory()
                await health.loadSleepRegularity()
                await health.loadSleepCalendarHistory()
                syncTargetFromStore()
                await health.loadRecovery()
            }
            .refreshable {
                await health.refresh()
                await health.loadSleepHistory()
                await health.loadSleepRegularity()
                await health.loadSleepCalendarHistory()
                await health.loadRecovery()
                syncTargetFromStore()
            }
        }
    }


    // MARK: 对标深化（原创）：占比 / 参考构成 / 睡眠债 / 体征范围 / 心率 / 月历

    private func stageShareSection(_ summary: SleepSummary) -> some View {
        HealthCard {
            VStack(alignment: .leading, spacing: 18) {
                Text("阶段占比").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                ForEach(SleepInsights.stageShares(summary: summary)) { row in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Circle().fill(HealthTheme.stageColor(row.stage)).frame(width: 15, height: 15)
                                .accessibilityHidden(true)
                            Text(row.stage.displayName).font(.subheadline)
                            Spacer()
                            Text("\(row.minutes) 分钟 · \(row.shareText)")
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(HealthTheme.muted.opacity(0.24))
                                Capsule().fill(HealthTheme.stageColor(row.stage))
                                    .frame(width: geo.size.width * CGFloat(min(max(row.share, 0), 1)))
                            }
                        }.frame(height: 14)
                        if let delta = row.deltaText {
                            Text(delta + "（参考区间只作对照，个体差异很大）")
                                .font(.caption).foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.stage.displayName) \(row.minutes) 分钟，占 \(row.shareText)" + (row.deltaText.map { "，\($0)，参考区间只作对照" } ?? ""))
                }
            }
        }
        .accessibilityIdentifier("sleep-stage-shares")
    }

    private func referenceScoreSection(_ summary: SleepSummary) -> some View {
        let change = [health.sleepRegularity?.medianOnsetChange,
                      health.sleepRegularity?.medianWakeChange].compactMap { $0 }.max()
        let score = SleepInsights.referenceScore(
            summary: summary,
            targetMinutes: hasSleepTarget ? Int(sleepTargetMinutes) : 480,
            regularityChangeMinutes: change)
        return HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 20) {
                    Text("睡眠参考分").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                    Spacer()
                    ZStack {
                        Circle().stroke(HealthTheme.muted.opacity(0.28), lineWidth: 14)
                        Circle()
                            .trim(from: 0, to: CGFloat(min(max(score.total, 0), 100)) / 100)
                            .stroke(HealthTheme.sleep,
                                    style: StrokeStyle(lineWidth: 14, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(score.total)").font(.system(.title, design: .rounded).weight(.bold)).tracking(-0.6).monospacedDigit()
                                .foregroundStyle(HealthTheme.ink)
                            Text("/ 100").font(.caption).foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .frame(width: 108, height: 108)
                    .accessibilityElement(children: .combine)
                }
                Text(score.compositionLine)
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                    .fixedSize(horizontal: false, vertical: true)
                if change == nil {
                    Text("规律分需要至少两个相邻日的记录，本次按 0 计。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                }
            }
        }
        .accessibilityIdentifier("sleep-reference-score")
    }

    @ViewBuilder private var sleepDebtSection: some View {
        if hasSleepTarget {
            let debt = SleepInsights.sleepDebt(days: health.sleepHistory,
                                               targetMinutes: Int(sleepTargetMinutes))
            let plan = SleepDeepening.debtRecoveryPlan(
                debt: debt, targetMinutes: Int(sleepTargetMinutes),
                typicalOnset: health.sleepRegularity30?.typicalOnset)
            HealthCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("睡眠债与今晚建议").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                    Text(debt.summaryLine).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    Divider().opacity(0.22)
                    Text(plan.summaryLine).font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(plan.lines, id: \.self) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Circle().fill(HealthTheme.sleep).frame(width: 11, height: 11)
                                .accessibilityHidden(true)
                            Text(line).font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text("只按有记录且数据正常的日子算；无记录不算欠债，睡过头也不抵债。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                }
            }
            .accessibilityIdentifier("sleep-debt")
        }
    }

    @ViewBuilder private var vitalsRangeSection: some View {
        HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("夜间体征与个人范围").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                ForEach(["oxygenSaturation", "respiratoryRate", "sleepingWristTemperature"], id: \.self) { id in
                    if let metric = HealthCatalog.byID[id] {
                        vitalsRangeRow(id: id, metric: metric)
                    }
                }
                Text("个人范围取近 30 天记录的常见区间，只和自己比，不作正常或异常判定。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-vitals-range")
    }

    private func vitalsRangeRow(id: String, metric: HealthMetric) -> some View {
        let history = (health.trends[id] ?? []).map(\.value)
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    Text(metric.name).font(.subheadline)
                    vitalsRangeValue(id: id, metric: metric, history: history, alignment: .leading)
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(metric.name).font(.subheadline)
                    Spacer()
                    vitalsRangeValue(id: id, metric: metric, history: history, alignment: .trailing)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func vitalsRangeValue(id: String, metric: HealthMetric, history: [Double],
                                  alignment: HorizontalAlignment) -> some View {
        if let reading = health.nightReadings[id] {
            let comparison = SleepInsights.vitalsComparison(current: reading.value, history: history)
            VStack(alignment: alignment, spacing: 2) {
                Text("\(metric.display(reading.value)) \(reading.unit)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(comparison.status.rawValue)
                    .font(.caption).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("无夜间记录").font(.subheadline).foregroundStyle(HealthTheme.muted)
        }
    }

    private func sleepHeartRateSection(_ window: ClosedRange<Date>) -> some View {
        let points = (health.trends["heartRate"] ?? []).filter {
            $0.recordedAt >= window.lowerBound && $0.recordedAt <= window.upperBound
        }
        return HealthCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("睡眠期间心率").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                if points.count >= 2 {
                    Chart(points) { point in
                        AreaMark(x: .value("时间", point.recordedAt),
                                 yStart: .value("基线", points.map(\.value).min() ?? 0),
                                 yEnd: .value("心率", point.value))
                            .foregroundStyle(LinearGradient(
                                colors: [HealthTheme.sleep.opacity(0.44),
                                         HealthTheme.sleep.opacity(0.08)],
                                startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("时间", point.recordedAt),
                                 y: .value("心率", point.value))
                            .foregroundStyle(HealthTheme.sleep)
                            .lineStyle(StrokeStyle(lineWidth: 3.75, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.catmullRom)
                        PointMark(x: .value("时间", point.recordedAt),
                                  y: .value("心率", point.value))
                            .foregroundStyle(HealthTheme.sleep)
                            .symbolSize(44)
                    }
                    .frame(height: heartChartHeight)
                    .chartYAxisLabel("次/分")
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("睡眠期间心率曲线")
                    .accessibilityValue("共 \(points.count) 个记录点，最低 \(Int((points.map(\.value).min() ?? 0).rounded())) 次每分，最高 \(Int((points.map(\.value).max() ?? 0).rounded())) 次每分")
                } else {
                    Text("这段睡眠期间心率记录点不足，画不出曲线；戴表睡觉并同步后这里会显示。")
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                }
            }
        }
        .accessibilityIdentifier("sleep-heart-rate")
    }

    @ViewBuilder private var sleepCalendarSection: some View {
        SectionHeadline(title: "睡眠月历", subtitle: "每天睡了多久，可往回翻 5 个月；空白是无记录，不代表没睡")
        HealthCard {
            let month = SleepDeepening.monthDate(offset: calendarMonthOffset,
                                                 from: Date(), calendar: .current) ?? Date()
            let cells = SleepInsights.monthCells(monthContaining: month,
                                                 days: health.sleepCalendarHistory)
            let summary = SleepDeepening.monthSummary(
                cells: cells,
                targetMinutes: hasSleepTarget ? Int(sleepTargetMinutes) : nil)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button {
                        calendarMonthOffset -= 1
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .disabled(!SleepDeepening.canGoBack(offset: calendarMonthOffset))
                    .accessibilityLabel("上一个月")
                    .accessibilityIdentifier("sleep-calendar-prev")
                    Spacer()
                    Text(month.formatted(.dateTime.year().month(.wide).locale(Locale(identifier: "zh_CN"))))
                        .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).monospacedDigit()
                    Spacer()
                    Button {
                        calendarMonthOffset += 1
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .disabled(!SleepDeepening.canGoForward(offset: calendarMonthOffset))
                    .accessibilityLabel("下一个月")
                    .accessibilityIdentifier("sleep-calendar-next")
                }
                HStack {
                    ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { name in
                        Text(name).font(.caption).foregroundStyle(HealthTheme.muted)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, cell in
                        calendarCellView(cell)
                    }
                }
                if health.sleepCalendarFailed {
                    Text("月历数据读取失败，请解锁设备后下拉刷新。")
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                } else {
                    Text(summary.summaryLine).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("按醒来日期归组；月汇总只算非异常的已记录日，未来日期不计。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-calendar")
    }

    private func calendarCellView(_ cell: SleepInsights.CalendarCell) -> some View {
        let isToday = cell.date.map { Calendar.current.isDateInToday($0) } ?? false
        return VStack(spacing: 2) {
            if let date = cell.date {
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                if let minutes = cell.asleepMinutes {
                    Text(cell.isAnomalous ? "异常" : "\(minutes / 60).\(minutes % 60 * 10 / 60)h")
                        .font(.caption2).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(cell.isAnomalous ? HealthTheme.v3Risk : HealthTheme.sleep)
                } else {
                    Text("—").font(.caption2).foregroundStyle(HealthTheme.muted)
                }
            } else {
                Text(" ").font(.caption)
                Text(" ").font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: calendarCellHeight)
        .background(cell.asleepMinutes == nil ? Color.clear : HealthTheme.sleep.opacity(0.22),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isToday ? HealthTheme.sleep : Color.clear, lineWidth: 3))
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(cell.date == nil)
        .accessibilityLabel(calendarCellLabel(cell, isToday: isToday))
    }

    private func calendarCellLabel(_ cell: SleepInsights.CalendarCell, isToday: Bool) -> String {
        guard let date = cell.date else { return "" }
        let day = date.formatted(.dateTime.month().day().weekday(.wide).locale(Locale(identifier: "zh_CN")))
        let prefix = isToday ? "今天，" : ""
        guard let minutes = cell.asleepMinutes else { return prefix + day + "，无睡眠记录" }
        if cell.isAnomalous { return prefix + day + "，睡眠数据异常" }
        return prefix + day + "，睡了 \(minutes / 60) 小时 \(minutes % 60) 分钟"
    }

    @ViewBuilder private var sleepGoalSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeadline(title: "睡眠目标与短缺", subtitle: "目标是你自己定的；短缺只按你已核实的日子算")
            HealthCard {
                VStack(alignment: .leading, spacing: 17) {
                    if hasSleepTarget {
                        Stepper("每晚睡眠目标 \(hoursText(sleepTargetMinutes))", onIncrement: { adjustTarget(by: 30) }, onDecrement: { adjustTarget(by: -30) })
                            .frame(minHeight: 44)
                    } else {
                        Text("还没有设置每晚睡眠目标，设置后这里会显示每天的短缺。")
                            .font(.subheadline).foregroundStyle(HealthTheme.muted)
                        Button("设置目标：8 小时") {
                            health.recoveryInputs.setSleepTarget(minutes: 480)
                            // Build 31: re-read the authoritative saved
                            // target instead of assuming the save worked.
                            syncTargetFromStore()
                            Task { await health.loadRecovery() }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    if let report = health.recoveryReport {
                        ForEach(report.days.reversed(), id: \.date) { day in
                            sleepGoalDayRow(day)
                            if day.date != report.days.first?.date { Divider().opacity(0.22) }
                        }
                        sleepShortfallTotals(report)
                    }
                    Text("短缺 = 目标 − 实际睡眠；睡够目标不记负数；未核实或数据异常的日子不计入短缺。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                }
            }
        }
    }

    private func sleepGoalDayRow(_ day: RecoveryLoadReport.Day) -> some View {
        let verified = health.recoveryInputs.isSleepVerified(on: day.date)
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(day.date.formatted(dayStyle))
                Spacer()
                Text(dayText(day))
            }
            .font(.subheadline)
            HStack(spacing: 12) {
                Text(verified ? "已核实" : "未核实")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(verified ? HealthTheme.ink : HealthTheme.muted)
                    .accessibilityLabel(verified ? "睡眠数据已核实" : "睡眠数据未核实")
                Spacer()
                if verified {
                    Button("取消核实") {
                        health.recoveryInputs.unverifySleep(on: day.date)
                        Task { await health.loadRecovery() }
                    }
                    .font(.caption)
                    .frame(minHeight: 44)
                    .accessibilityLabel("取消核实\(day.date.formatted(dayStyle))的睡眠数据")
                } else if day.latestSleepSampleEnd != nil {
                    Button("确认数据完整") {
                        health.recoveryInputs.verifySleep(on: day.date)
                        Task { await health.loadRecovery() }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityLabel("确认\(day.date.formatted(dayStyle))的睡眠数据完整")
                }
            }
        }
    }

    @ViewBuilder private func sleepShortfallTotals(_ report: RecoveryLoadReport) -> some View {
        let shortfalls = report.days.compactMap(\.shortfallMinutes)
        if let total = report.totalShortfallMinutes {
            Text("近 7 天累计短缺 \(hoursText(Double(total)))")
                .font(.subheadline.weight(.semibold))
        } else if !shortfalls.isEmpty {
            Text("局部总和（\(shortfalls.count)/7 天有值）：\(hoursText(shortfalls.reduce(0, +)))")
                .font(.subheadline.weight(.semibold))
            Text("有 \(report.days.filter { $0.shortfallMinutes == nil }.count) 天短缺未知，无法汇总完整总和。")
                .font(.subheadline).foregroundStyle(HealthTheme.muted)
        } else {
            Text("有 \(report.days.filter { $0.shortfallMinutes == nil }.count) 天短缺未知，无法汇总累计短缺。")
                .font(.subheadline).foregroundStyle(HealthTheme.muted)
        }
    }

    private func adjustTarget(by delta: Double) {
        let next = SleepTargetPolicy.clamped(sleepTargetMinutes + delta)
        health.recoveryInputs.setSleepTarget(minutes: next)
        // Build 31: re-read the authoritative saved target. A failed
        // save rolls the store back, so the previous target comes back.
        syncTargetFromStore()
        Task { await health.loadRecovery() }
    }

    /// Build 31: the sleep target shown on this page always mirrors the
    /// authoritative saved value, never an optimistic local edit.
    private func syncTargetFromStore() {
        if let target = health.recoveryInputs.sleepTargetMinutes {
            hasSleepTarget = true
            sleepTargetMinutes = target
        } else {
            hasSleepTarget = false
        }
    }

    private func hoursText(_ minutes: Double) -> String {
        let total = Int(minutes)
        if total % 60 == 0 { return "\(total / 60) 小时" }
        return "\(total / 60) 小时 \(total % 60) 分钟"
    }

    /// Build 31: an anomalous day shows its capped total with an explicit
    /// "数据异常" marker; the raw pre-cap total stays on the day for
    /// traceability but is not presented as real sleep.
    private func sleepHistoryDayText(_ day: SleepHistoryDay) -> String {
        guard day.hasRecord else { return "无记录" }
        let text = "\(day.asleepMinutes / 60)小时\(day.asleepMinutes % 60)分钟"
        return day.isAnomalous ? text + " · 数据异常" : text
    }

    private func dayText(_ day: RecoveryLoadReport.Day) -> String {
        // Build 31: an anomalous day is excluded from shortfall, never
        // read as real sleep.
        if day.isSleepAnomalous {
            return "数据异常，不计入短缺"
        }
        guard let minutes = day.sleepMinutes else {
            return day.latestSleepSampleEnd == nil ? "无记录" : "有记录，未核实"
        }
        let slept = hoursText(Double(minutes))
        guard let shortfall = day.shortfallMinutes else { return "睡了 \(slept)" }
        if shortfall > 0 {
            return "睡了 \(slept)，短缺 \(shortfall) 分钟"
        }
        return "睡了 \(slept)，已达标"
    }

    @ViewBuilder private var sleepStatus: some View {
        if !health.isHealthAvailable {
            EmptyHealthState(title: "健康数据不可用", detail: "此设备无法读取 Apple 健康数据。", symbol: "moon.zzz.fill")
        } else if health.isLoading {
            ProgressView("正在读取睡眠记录")
                .frame(maxWidth: .infinity, minHeight: 216)
        } else if health.sleepReadFailed {
            EmptyHealthState(title: "睡眠数据读取失败", detail: "请解锁设备后下拉刷新。", symbol: "exclamationmark.triangle")
        } else if !health.hasRequestedAccess && health.lastRefreshedAt == nil {
            EmptyHealthState(title: "连接 Apple 健康", detail: "连接后可查看最近一次睡眠的时长、分期和夜间体征。", symbol: "moon.zzz.fill")
            Button("请求健康访问") { Task { await health.connectAndRefresh() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(maxWidth: .infinity)
        } else {
            EmptyHealthState(title: "暂无可读取的睡眠记录", detail: "最近 36 小时内未读取到睡眠分期。可在 Apple 健康中检查睡眠记录与共享权限。", symbol: "moon.zzz.fill")
        }
    }

    @ViewBuilder private var sleepHistorySection: some View {
        SectionHeadline(title: "近 7 日睡眠时长", subtitle: "按醒来日期归组，缺失不补算；超过 24 小时的异常长记录只计窗口内部分；单日最多计当日实际分钟数；数据异常的日子会标注出来")
        HealthCard {
            VStack(alignment: .leading, spacing: 18) {
                if health.sleepHistoryFailed {
                    EmptyHealthState(title: "读取 7 日睡眠失败", detail: "请解锁设备后下拉刷新。", symbol: "exclamationmark.triangle")
                } else if health.sleepHistory.allSatisfy({ !$0.hasRecord }) {
                    EmptyHealthState(title: "暂无 7 日睡眠记录", detail: "最近 7 天内未读取到睡眠分期。可在 Apple 健康中检查睡眠记录与共享权限。", symbol: "moon.zzz.fill")
                        .frame(minHeight: 216)
                } else {
                    sleepHistoryChart
                    sleepHistoryAverageLine
                    ForEach(health.sleepHistory) { day in
                        sleepHistoryRow(day)
                        if day.date != health.sleepHistory.last?.date { Divider().opacity(0.22) }
                    }
                }
                Text("无记录的日子不代表当晚没睡，可能是未戴表、未授权或未记录；不跨缺失天数连线或补算。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
    }


    @ViewBuilder private var sleepHistoryChart: some View {
        Chart {
            ForEach(health.sleepHistory) { day in
                BarMark(x: .value("日期", day.date, unit: .day),
                    y: .value("睡眠分钟", day.asleepMinutes),
                    width: .fixed(26))
                .cornerRadius(14)
                .foregroundStyle(day.isAnomalous ? HealthTheme.v3Risk
                    : (day.hasRecord ? HealthTheme.sleep : HealthTheme.muted.opacity(0.48)))
            }
            if hasSleepTarget {
                RuleMark(y: .value("目标", sleepTargetMinutes))
                    .foregroundStyle(HealthTheme.sleep.opacity(0.88))
                    .lineStyle(StrokeStyle(lineWidth: 2.75, dash: [5, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("目标 \(hoursText(sleepTargetMinutes))")
                            .font(.caption2).foregroundStyle(HealthTheme.muted)
                    }
            }
        }
        .frame(height: historyChartHeight)
        .chartYScale(domain: 0...600)
        .chartYAxis {
            AxisMarks(values: [240, 360, 480]) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) {
                        Text("\(Int(minutes / 60))小时").font(.caption2)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 7)) {
                AxisValueLabel(format: .dateTime.weekday(.abbreviated).locale(Locale(identifier: "zh_CN")))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("近 7 日每日睡眠时长")
        .accessibilityValue(historyChartAccessibilityValue)
    }

    private var historyChartAccessibilityValue: String {
        let recorded = health.sleepHistory.filter(\.hasRecord)
        guard !recorded.isEmpty else { return "暂无记录" }
        let average = recorded.reduce(0) { $0 + $1.asleepMinutes } / recorded.count
        return "有记录 \(recorded.count) 天，平均 \(average / 60) 小时 \(average % 60) 分钟；无记录的日子不补算"
    }

    @ViewBuilder private var sleepHistoryAverageLine: some View {
        let recorded = health.sleepHistory.filter(\.hasRecord)
        if !recorded.isEmpty {
            let average = recorded.reduce(0) { $0 + $1.asleepMinutes } / recorded.count
            HStack(spacing: 12) {
                Circle().fill(HealthTheme.sleep).frame(width: 15, height: 15)
                    .accessibilityHidden(true)
                Text("有记录 \(recorded.count) 天 · 平均 \(average / 60)小时\(average % 60)分钟")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(HealthTheme.ink)
                Spacer()
            }
        }
    }

    private func sleepHistoryRow(_ day: SleepHistoryDay) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(day.date.formatted(.dateTime.month().day().weekday(.abbreviated)
                .locale(Locale(identifier: "zh_CN"))))
                .font(.subheadline).monospacedDigit().foregroundStyle(HealthTheme.muted)
            Spacer()
            Text(sleepHistoryDayText(day))
                .font(.body.weight(.semibold)).monospacedDigit()
                .foregroundStyle(day.hasRecord ? HealthTheme.ink : HealthTheme.muted)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var sleepRegularitySection: some View {
        SectionHeadline(title: "睡眠时间规律", subtitle: "近七个完整日 · 按醒来日期归组")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if health.sleepRegularityFailed {
                    Text("读取睡眠规律失败，请解锁设备后下拉刷新。")
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                } else if let result = health.sleepRegularity {
                    LabeledContent("有记录天数", value: "\(result.observedDays) / 7")
                    LabeledContent("可比较的相邻日", value: "\(result.adjacentPairs) 对")
                    if let onset = result.medianOnsetChange, let wake = result.medianWakeChange {
                        LabeledContent("入睡时刻变动中位数", value: "\(Int(onset.rounded())) 分钟")
                        LabeledContent("醒来时刻变动中位数", value: "\(Int(wake.rounded())) 分钟")
                    } else {
                        Text("至少需要两个相邻日期的睡眠记录。")
                            .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    }
                    Text("以分期记录的首末睡眠样本估计入睡与醒来时刻；分段作息或记录缺失会影响结果。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                } else {
                    ProgressView("读取睡眠规律")
                }
            }
        }
    }

    // MARK: Build 73 线B：30 日规律性 / 活动周趋势 / 体征趋势

    @ViewBuilder private var sleepRegularity30Section: some View {
        SectionHeadline(title: "作息规律（近 30 天）", subtitle: "典型入睡醒来时刻与周末时差 · 只和自己比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if health.sleepRegularityFailed {
                    Text("读取作息规律失败，请解锁设备后下拉刷新。")
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                } else if let result = health.sleepRegularity30 {
                    if let onset = result.typicalOnset, let wake = result.typicalWake {
                        LabeledContent("典型入睡", value: SleepActivityInsights.clockText(onset))
                        LabeledContent("典型醒来", value: SleepActivityInsights.clockText(wake))
                        if let onsetSpread = result.onsetSpread, let wakeSpread = result.wakeSpread {
                            LabeledContent("入睡时刻散布（中间一半）", value: "约 \(Int(onsetSpread.rounded())) 分钟")
                            LabeledContent("醒来时刻散布（中间一半）", value: "约 \(Int(wakeSpread.rounded())) 分钟")
                        }
                    }
                    Text(result.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("以主睡眠分期首末样本估计时刻；午睡不计，缺失夜不补。散布越小作息越齐整，这里不打分。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                } else {
                    ProgressView("读取作息规律")
                }
            }
        }
        .accessibilityIdentifier("sleep-regularity-30")
    }

    @ViewBuilder private var regularityTrendSection: some View {
        SectionHeadline(title: "作息规律趋势（近 4 周）", subtitle: "逐周典型入睡醒来时刻 · 近两周与前两周对比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if health.sleepRegularityFailed {
                    Text("读取作息趋势失败，请解锁设备后下拉刷新。")
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                } else if let trend = health.sleepRegularityTrend {
                    ForEach(trend.weeks, id: \.weekIndex) { week in
                        HStack(alignment: .firstTextBaseline) {
                            Text(["三周前", "两周前", "上一周", "最近一周"][week.weekIndex])
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                            Spacer()
                            if let onset = week.typicalOnset, let wake = week.typicalWake {
                                Text("\(SleepActivityInsights.clockText(onset)) 睡 · \(SleepActivityInsights.clockText(wake)) 醒 · \(week.nights) 夜")
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                            } else {
                                Text("记录 \(week.nights) 夜，不足 4 夜不给典型时刻")
                                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(trend.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("以主睡眠分期首末样本估计时刻；午睡不计，缺失夜不补，只和自己比，不打分。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                } else {
                    ProgressView("读取作息趋势")
                }
            }
        }
        .accessibilityIdentifier("sleep-regularity-trend")
    }

    // MARK: Build 82 睡眠深化二期：阶段稳定性 / 周末补觉

    @ViewBuilder private var stageStabilitySection: some View {
        SectionHeadline(title: "阶段稳定性", subtitle: "近 32 天多夜占比波动 · 只和自己比")
        HealthCard {
            let report = SleepDeepeningPhase2.stageStability(
                nights: health.sleepStageNights, calendar: .current)
            VStack(alignment: .leading, spacing: 17) {
                ForEach(report.rows) { row in
                    LabeledContent(row.stage.displayName,
                                   value: row.medianShare.map {
                                       "中位 \(Int(($0 * 100).rounded()))% · \(row.level.rawValue)"
                                   } ?? row.level.rawValue)
                        .accessibilityElement(children: .combine)
                }
                Text(report.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("按醒来日聚合分期（午睡同日并入），总睡眠不足 3 小时的夜不计；占比波动受佩戴与分期算法影响。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-stage-stability")
    }

    @ViewBuilder private var weekendCatchUpSection: some View {
        SectionHeadline(title: "周末补觉", subtitle: "近 8 周醒来日口径 · 周六周日醒来算周末")
        HealthCard {
            let result = SleepDeepeningPhase2.weekendCatchUp(
                days: health.sleepCalendarHistory, endingAt: Date(),
                targetMinutes: hasSleepTarget ? Int(sleepTargetMinutes) : nil,
                calendar: .current)
            VStack(alignment: .leading, spacing: 17) {
                if let weekday = result.weekdayAverage, let weekend = result.weekendAverage {
                    LabeledContent("工作日醒来日均",
                                   value: "\(weekday / 60) 小时 \(weekday % 60) 分 · \(result.weekdayDays) 天")
                    LabeledContent("周末醒来日均",
                                   value: "\(weekend / 60) 小时 \(weekend % 60) 分 · \(result.weekendDays) 天")
                }
                Text(result.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("异常日与无记录日不进平均；补觉只描述时长差，不代表恢复程度。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-weekend-catchup")
    }

    // MARK: Build 86 睡眠深化三期：入睡规律 / 睡眠效率

    @ViewBuilder private var bedtimeRegularitySection: some View {
        SectionHeadline(title: "入睡时刻规律", subtitle: "近 28 个完整日主睡眠 · 只和自己比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase3 {
                    Text(report.regularityLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepRegularityFailed {
                    Text("作息数据读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取入睡规律")
                }
                Text("以主睡眠首个分期样本估计入睡时刻，午睡不计、缺失夜不补；规律只描述时刻散布，不打分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-bedtime-regularity")
    }

    @ViewBuilder private var sleepEfficiencySection: some View {
        SectionHeadline(title: "睡眠效率趋势", subtitle: "近两周与再前两周 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase3 {
                    Text(report.efficiencyLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepRegularityFailed {
                    Text("作息数据读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取睡眠效率")
                }
                Text("效率为主睡眠时段内实际睡着占比（睡着 ÷ 首末样本跨度），不是卧床效率；受分期算法影响，只看自己的变化。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-trend")
    }

    // MARK: Build 91 睡眠深化四期：醒来规律 / 午睡规律

    @ViewBuilder private var wakeRegularitySection: some View {
        SectionHeadline(title: "醒来时刻规律", subtitle: "近 28 个完整日主睡眠 · 只和自己比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase4 {
                    Text(report.wakeLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepRegularityFailed {
                    Text("作息数据读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取醒来规律")
                }
                Text("以主睡眠末个分期样本估计醒来时刻，午睡不计、缺失夜不补；规律只描述时刻散布，不打分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-wake-regularity")
    }

    @ViewBuilder private var napPatternSection: some View {
        SectionHeadline(title: "午睡规律", subtitle: "近 28 个完整日 · 白天 15–179 分钟记录")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase4 {
                    Text(report.napLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepRegularityFailed {
                    Text("作息数据读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取午睡规律")
                }
                Text("午睡只数手表记录到的白天短睡；没记到不等于没午睡，也不评价该不该午睡。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-nap-pattern")
    }

    // MARK: Build 96 睡眠深化五期：时长季节趋势 / 效率周历

    @ViewBuilder private var seasonalDurationSection: some View {
        SectionHeadline(title: "时长季节趋势", subtitle: "最近五个季节主睡眠 · 只和自己比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase5 {
                    ForEach(report.seasonalDuration.seasons.reversed(), id: \.label) { season in
                        Text(season.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.seasonalDuration.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取季节趋势")
                }
                Text("数据来自近约 186 天记录，更早季节可能只有部分记录；没有记录不等于当时没睡好，季节差不代表睡得好坏。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-seasonal-duration")
    }

    @ViewBuilder private var efficiencyCalendarSection: some View {
        SectionHeadline(title: "效率周历", subtitle: "8 个完整周与本周至今 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase5 {
                    ForEach(report.efficiencyCalendar.weeks.reversed(), id: \.label) { week in
                        Text(week.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.efficiencyCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率周历")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；本周至今不与整周比，只看自己的变化。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-calendar")
    }

    // MARK: Build 101 睡眠深化六期：时长年龄分布 / 效率季节趋势

    @ViewBuilder private var durationAgeSection: some View {
        SectionHeadline(title: "时长年龄分布", subtitle: "按醒来距今分四档 · 只和自己比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase6 {
                    ForEach(report.durationAge.bands, id: \.label) { band in
                        Text(band.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.durationAge.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取年龄分布")
                }
                Text("数据来自近约 186 天记录，更早的记录不在分布内；年龄只说明记录新不新，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-age-distribution")
    }

    @ViewBuilder private var seasonalEfficiencySection: some View {
        SectionHeadline(title: "效率季节趋势", subtitle: "最近五个季节主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase6 {
                    ForEach(report.seasonalEfficiency.seasons.reversed(), id: \.label) { season in
                        Text(season.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.seasonalEfficiency.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取季节趋势")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；数据来自近约 186 天记录，更早季节可能只有部分记录，没有记录不等于当时没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-seasonal")
    }

    // MARK: Build 106 睡眠深化七期：时长周历 / 效率周历拆分

    @ViewBuilder private var durationWeeklySection: some View {
        SectionHeadline(title: "时长周历", subtitle: "8 个完整周与本周至今 · 按醒来日归周")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase7 {
                    ForEach(report.durationCalendar.weeks.reversed(), id: \.label) { week in
                        Text(week.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.durationCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长周历")
                }
                Text("工作日与周末按醒来日拆分；本周至今只含截至昨日的醒来日、不与整周比，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-weekly-calendar")
    }

    @ViewBuilder private var efficiencyWeeklySplitSection: some View {
        SectionHeadline(title: "效率周历", subtitle: "逐周拆工作日与周末醒来 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase7 {
                    ForEach(report.efficiencyCalendar.weeks.reversed(), id: \.label) { week in
                        Text(week.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.efficiencyCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率周历")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；与上方整周效率周历区别是逐周拆工作日与周末，没有记录不等于当时没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-weekly-split")
    }

    // MARK: Build 111 睡眠深化八期：时长月历 / 效率月历拆分

    @ViewBuilder private var durationMonthlySection: some View {
        SectionHeadline(title: "时长月历", subtitle: "6 个完整月与本月至今 · 按醒来日归月")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase8 {
                    ForEach(report.durationCalendar.months.reversed(), id: \.label) { month in
                        Text(month.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.durationCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长月历")
                }
                Text("上下半月按醒来日拆分；本月至今只含截至昨日的醒来日、不与整月比，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-monthly-calendar")
    }

    @ViewBuilder private var efficiencyMonthlySplitSection: some View {
        SectionHeadline(title: "效率月历", subtitle: "逐月拆上下半月醒来 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase8 {
                    ForEach(report.efficiencyCalendar.months.reversed(), id: \.label) { month in
                        Text(month.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.efficiencyCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率月历")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；与上方周历区别是看逐月走向，没有记录不等于当时没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-monthly-split")
    }

    // MARK: Build 116 睡眠深化九期：时长季度 / 效率季度拆分

    @ViewBuilder private var durationQuarterlySection: some View {
        SectionHeadline(title: "时长季度", subtitle: "3 个完整季度与本季度至今 · 按醒来日归季")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase9 {
                    ForEach(report.durationCalendar.quarters.reversed(), id: \.label) { quarter in
                        Text(quarter.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.durationCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长季度")
                }
                Text("季内三月按醒来日拆分；本季度至今只含截至昨日的醒来日、不与整季比，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-quarterly-calendar")
    }

    @ViewBuilder private var efficiencyQuarterlySplitSection: some View {
        SectionHeadline(title: "效率季度", subtitle: "逐季拆季内三月醒来 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase9 {
                    ForEach(report.efficiencyCalendar.quarters.reversed(), id: \.label) { quarter in
                        Text(quarter.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.efficiencyCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率季度")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；与上方月历区别是看逐季走向，没有记录不等于当时没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-quarterly-split")
    }

    // MARK: Build 121 睡眠深化十期：时长年度 / 效率年度拆分

    @ViewBuilder private var durationAnnualSection: some View {
        SectionHeadline(title: "时长年度", subtitle: "上一完整自然年与本年至今 · 按醒来日归年")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase10 {
                    ForEach(report.durationCalendar.years.reversed(), id: \.label) { year in
                        Text(year.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.durationCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长年度")
                }
                Text("年内四季按醒来日拆分；本年至今只含截至昨日的醒来日、不与整年比，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-annual-calendar")
    }

    @ViewBuilder private var efficiencyAnnualSplitSection: some View {
        SectionHeadline(title: "效率年度", subtitle: "逐年拆年内四季醒来 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase10 {
                    ForEach(report.efficiencyCalendar.years.reversed(), id: \.label) { year in
                        Text(year.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.efficiencyCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率年度")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；与上方季度区别是看逐年走向，没有记录不等于当时没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-annual-split")
    }

    // MARK: Build 126 睡眠深化十一期：入睡时段 / 醒来时段

    @ViewBuilder private var onsetDaypartSection: some View {
        SectionHeadline(title: "入睡时段", subtitle: "近 90 个完整日主睡眠 · 按入睡时刻分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase11 {
                    ForEach(report.onsetCalendar.bands, id: \.label) { band in
                        Text(band.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.onsetCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取入睡时段")
                }
                Text("入睡时刻以主睡眠首个样本估计，午睡不计；时段分布只描述记录到的作息，不判断早睡晚睡好坏。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-onset-daypart")
    }

    @ViewBuilder private var wakeDaypartSection: some View {
        SectionHeadline(title: "醒来时段", subtitle: "近 90 个完整日主睡眠 · 按醒来时刻分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase11 {
                    ForEach(report.wakeCalendar.bands, id: \.label) { band in
                        Text(band.lineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.wakeCalendar.summaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取醒来时段")
                }
                Text("醒来时刻以主睡眠末个样本估计，今天醒来未算完整日不计；没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-wake-daypart")
    }

    // MARK: Build 131 睡眠深化十二期：时长工作日周末 / 效率工作日周末

    @ViewBuilder private var durationWeekdayWeekendSection: some View {
        SectionHeadline(title: "时长工作日周末", subtitle: "近 90 个完整日主睡眠 · 按醒来日分两组")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase12 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长工作日周末")
                }
                Text("只按星期几分，节假日和调休不识别；周五夜睡到周六醒来算周末组，两组差不判断哪组睡得更好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-weekday-weekend")
    }

    @ViewBuilder private var efficiencyWeekdayWeekendSection: some View {
        SectionHeadline(title: "效率工作日周末", subtitle: "近 90 个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase12 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率工作日周末")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-weekday-weekend")
    }

    // MARK: Build 136 睡眠深化十三期：时长星期几 / 效率星期几

    @ViewBuilder private var durationWeekdaySection: some View {
        SectionHeadline(title: "时长星期几", subtitle: "近 90 个完整日主睡眠 · 按醒来日分七组")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase13 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长星期几")
                }
                Text("只按星期几分，节假日和调休不识别；周五夜睡到周六醒来算周六组，各组差不判断哪天睡得更好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-weekday")
    }

    @ViewBuilder private var efficiencyWeekdaySection: some View {
        SectionHeadline(title: "效率星期几", subtitle: "近 90 个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase13 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率星期几")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-weekday")
    }

    // MARK: Build 141 睡眠深化十四期：时长月份 / 效率月份

    @ViewBuilder private var durationMonthSection: some View {
        SectionHeadline(title: "时长月份", subtitle: "近 800 个完整日主睡眠 · 按醒来日分十二组")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase14 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长月份")
                }
                Text("不同年份的同月合并，各月天数和出现次数不同，夜数和占比不直接比多少；各组差不判断哪个月睡得更好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-month")
    }

    @ViewBuilder private var efficiencyMonthSection: some View {
        SectionHeadline(title: "效率月份", subtitle: "近 800 个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase14 {
                    ForEach(report.calendar.groups, id: \.label) { group in
                        Text(group.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.calendar.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率月份")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-month")
    }

    // MARK: Build 146 睡眠深化十五期：时长近30天对照 / 效率近30天对照

    @ViewBuilder private var durationRolling30Section: some View {
        SectionHeadline(title: "时长近30天对照", subtitle: "近30个完整日与此前30个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase15 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近30天对照")
                }
                Text("滚动窗口，今天不进对照，和月历、月份口径不同；两段差不判断哪段睡得更好，睡得久不等于睡得好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling30")
    }

    @ViewBuilder private var efficiencyRolling30Section: some View {
        SectionHeadline(title: "效率近30天对照", subtitle: "近30个完整日与此前30个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase15 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近30天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling30")
    }

    // MARK: Build 151 睡眠深化十六期：时长近7天对照 / 效率近7天对照

    @ViewBuilder private var durationRolling7Section: some View {
        SectionHeadline(title: "时长近7天对照", subtitle: "近7个完整日与此前7个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase16 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近7天对照")
                }
                Text("短窗滚动对照，今天不进对照，和周历、近30天对照口径不同；每段只有 7 天，中位数更易被单夜左右；两段差不判断哪段睡得更好，睡得久不等于睡得好，也不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling7")
    }

    @ViewBuilder private var efficiencyRolling7Section: some View {
        SectionHeadline(title: "效率近7天对照", subtitle: "近7个完整日与此前7个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase16 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近7天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling7")
    }

    // MARK: Build 156 睡眠深化十七期：时长近14天对照 / 效率近14天对照

    @ViewBuilder private var durationRolling14Section: some View {
        SectionHeadline(title: "时长近14天对照", subtitle: "近14个完整日与此前14个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase17 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近14天对照")
                }
                Text("中窗滚动对照，今天不进对照，和周历、近30天对照、近7天对照口径不同；每段 14 天，比 7 天窗稍稳、比 30 天窗更贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling14")
    }

    @ViewBuilder private var efficiencyRolling14Section: some View {
        SectionHeadline(title: "效率近14天对照", subtitle: "近14个完整日与此前14个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase17 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近14天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling14")
    }

    // MARK: Build 161 睡眠深化十八期：时长近21天对照 / 效率近21天对照

    @ViewBuilder private var durationRolling21Section: some View {
        SectionHeadline(title: "时长近21天对照", subtitle: "近21个完整日与此前21个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase18 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近21天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照口径不同；每段 21 天，比 14 天窗稍稳、比 30 天窗更贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling21")
    }

    @ViewBuilder private var efficiencyRolling21Section: some View {
        SectionHeadline(title: "效率近21天对照", subtitle: "近21个完整日与此前21个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase18 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近21天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling21")
    }

    // MARK: Build 166 睡眠深化十九期：时长近28天对照 / 效率近28天对照

    @ViewBuilder private var durationRolling28Section: some View {
        SectionHeadline(title: "时长近28天对照", subtitle: "近28个完整日与此前28个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase19 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近28天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照口径不同；每段 28 天（约四周），比 21 天窗稍稳、比 30 天窗更贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling28")
    }

    @ViewBuilder private var efficiencyRolling28Section: some View {
        SectionHeadline(title: "效率近28天对照", subtitle: "近28个完整日与此前28个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase19 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近28天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling28")
    }

    // MARK: Build 171 睡眠深化二十期：时长近35天对照 / 效率近35天对照

    @ViewBuilder private var durationRolling35Section: some View {
        SectionHeadline(title: "时长近35天对照", subtitle: "近35个完整日与此前35个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase20 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近35天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照口径不同；每段 35 天（约五周），比 28 天窗稍稳、比 30 天窗记录更多但略不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling35")
    }

    @ViewBuilder private var efficiencyRolling35Section: some View {
        SectionHeadline(title: "效率近35天对照", subtitle: "近35个完整日与此前35个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase20 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近35天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling35")
    }

    // MARK: Build 176 睡眠深化二十一期：时长近42天对照 / 效率近42天对照

    @ViewBuilder private var durationRolling42Section: some View {
        SectionHeadline(title: "时长近42天对照", subtitle: "近42个完整日与此前42个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase21 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近42天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照口径不同；每段 42 天（约六周），比 35 天窗稍稳、比 30 天窗记录更多但略不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling42")
    }

    @ViewBuilder private var efficiencyRolling42Section: some View {
        SectionHeadline(title: "效率近42天对照", subtitle: "近42个完整日与此前42个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase21 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近42天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling42")
    }

    // MARK: Build 181 睡眠深化二十二期：时长近49天对照 / 效率近49天对照

    @ViewBuilder private var durationRolling49Section: some View {
        SectionHeadline(title: "时长近49天对照", subtitle: "近49个完整日与此前49个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase22 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近49天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照口径不同；每段 49 天（约七周），比 42 天窗稍稳、比 30 天窗记录更多但略不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling49")
    }

    @ViewBuilder private var efficiencyRolling49Section: some View {
        SectionHeadline(title: "效率近49天对照", subtitle: "近49个完整日与此前49个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase22 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近49天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling49")
    }

    // MARK: Build 186 睡眠深化二十三期：时长近56天对照 / 效率近56天对照

    @ViewBuilder private var durationRolling56Section: some View {
        SectionHeadline(title: "时长近56天对照", subtitle: "近56个完整日与此前56个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase23 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近56天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照口径不同；每段 56 天（约八周），比 49 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling56")
    }

    @ViewBuilder private var efficiencyRolling56Section: some View {
        SectionHeadline(title: "效率近56天对照", subtitle: "近56个完整日与此前56个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase23 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近56天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling56")
    }

    // MARK: Build 191 睡眠深化二十四期：时长近63天对照 / 效率近63天对照

    @ViewBuilder private var durationRolling63Section: some View {
        SectionHeadline(title: "时长近63天对照", subtitle: "近63个完整日与此前63个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase24 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近63天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照口径不同；每段 63 天（约九周），比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling63")
    }

    @ViewBuilder private var efficiencyRolling63Section: some View {
        SectionHeadline(title: "效率近63天对照", subtitle: "近63个完整日与此前63个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase24 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近63天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling63")
    }

    // MARK: Build 196 睡眠深化二十五期：时长近70天对照 / 效率近70天对照

    @ViewBuilder private var durationRolling70Section: some View {
        SectionHeadline(title: "时长近70天对照", subtitle: "近70个完整日与此前70个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase25 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近70天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照口径不同；每段 70 天（约十周），比 63 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与时段内睡着占比构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling70")
    }

    @ViewBuilder private var efficiencyRolling70Section: some View {
        SectionHeadline(title: "效率近70天对照", subtitle: "近70个完整日与此前70个完整日主睡眠 · 时段内睡着占比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase25 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.efficiencyLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.efficiencySummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取效率近70天对照")
                }
                Text("效率为主睡眠时段内实际睡着占比，不是卧床效率；没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-efficiency-rolling70")
    }

    // MARK: Build 201 睡眠深化二十六期：时长近77天对照 / 深睡占比近77天对照

    @ViewBuilder private var durationRolling77Section: some View {
        SectionHeadline(title: "时长近77天对照", subtitle: "近77个完整日与此前77个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase26 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近77天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照口径不同；每段 77 天（约十一周），比 70 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling77")
    }

    @ViewBuilder private var deepRolling77Section: some View {
        SectionHeadline(title: "深睡占比近77天对照", subtitle: "近77个完整日与此前77个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase26 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近77天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling77")
    }

    // MARK: Build 206 睡眠深化二十七期：时长近84天对照 / 深睡占比近84天对照

    @ViewBuilder private var durationRolling84Section: some View {
        SectionHeadline(title: "时长近84天对照", subtitle: "近84个完整日与此前84个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase27 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近84天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照口径不同；每段 84 天（约十二周），比 77 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling84")
    }

    @ViewBuilder private var deepRolling84Section: some View {
        SectionHeadline(title: "深睡占比近84天对照", subtitle: "近84个完整日与此前84个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase27 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近84天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling84")
    }

    // MARK: Build 211 睡眠深化二十八期：时长近91天对照 / 深睡占比近91天对照
    @ViewBuilder private var durationRolling91Section: some View {
        SectionHeadline(title: "时长近91天对照", subtitle: "近91个完整日与此前91个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase28 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近91天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照口径不同；每段 91 天（约十三周），比 84 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling91")
    }

    @ViewBuilder private var deepRolling91Section: some View {
        SectionHeadline(title: "深睡占比近91天对照", subtitle: "近91个完整日与此前91个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase28 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近91天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling91")
    }

    // MARK: Build 216 睡眠深化二十九期：时长近98天对照 / 深睡占比近98天对照
    @ViewBuilder private var durationRolling98Section: some View {
        SectionHeadline(title: "时长近98天对照", subtitle: "近98个完整日与此前98个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase29 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近98天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照口径不同；每段 98 天（约十四周），比 91 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling98")
    }

    @ViewBuilder private var deepRolling98Section: some View {
        SectionHeadline(title: "深睡占比近98天对照", subtitle: "近98个完整日与此前98个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase29 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近98天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling98")
    }

    // MARK: Build 221 睡眠深化三十期：时长近105天对照 / 深睡占比近105天对照
    @ViewBuilder private var durationRolling105Section: some View {
        SectionHeadline(title: "时长近105天对照", subtitle: "近105个完整日与此前105个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase30 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近105天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照口径不同；每段 105 天（约十五周），比 98 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling105")
    }

    @ViewBuilder private var deepRolling105Section: some View {
        SectionHeadline(title: "深睡占比近105天对照", subtitle: "近105个完整日与此前105个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase30 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近105天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling105")
    }

    // MARK: Build 226 睡眠深化三十一期：时长近112天对照 / 深睡占比近112天对照
    @ViewBuilder private var durationRolling112Section: some View {
        SectionHeadline(title: "时长近112天对照", subtitle: "近112个完整日与此前112个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase31 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近112天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照口径不同；每段 112 天（约十六周），比 105 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling112")
    }

    @ViewBuilder private var deepRolling112Section: some View {
        SectionHeadline(title: "深睡占比近112天对照", subtitle: "近112个完整日与此前112个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase31 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近112天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling112")
    }

    // MARK: Build 231 睡眠深化三十二期：时长近119天对照 / 深睡占比近119天对照
    @ViewBuilder private var durationRolling119Section: some View {
        SectionHeadline(title: "时长近119天对照", subtitle: "近119个完整日与此前119个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase32 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近119天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照口径不同；每段 119 天（约十七周），比 112 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling119")
    }

    @ViewBuilder private var deepRolling119Section: some View {
        SectionHeadline(title: "深睡占比近119天对照", subtitle: "近119个完整日与此前119个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase32 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近119天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling119")
    }

    // MARK: Build 236 睡眠深化三十三期：时长近126天对照 / 深睡占比近126天对照
    @ViewBuilder private var durationRolling126Section: some View {
        SectionHeadline(title: "时长近126天对照", subtitle: "近126个完整日与此前126个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase33 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近126天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照口径不同；每段 126 天（约十八周），比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling126")
    }

    @ViewBuilder private var deepRolling126Section: some View {
        SectionHeadline(title: "深睡占比近126天对照", subtitle: "近126个完整日与此前126个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 15) {
                if let report = health.sleepPhase33 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近126天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling126")
    }

    // MARK: Build 241 睡眠深化三十四期：时长近133天对照 / 深睡占比近133天对照
    @ViewBuilder private var durationRolling133Section: some View {
        SectionHeadline(title: "时长近133天对照", subtitle: "近133个完整日与此前133个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase34 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近133天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照口径不同；每段 133 天（约十九周），比 126 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling133")
    }

    @ViewBuilder private var deepRolling133Section: some View {
        SectionHeadline(title: "深睡占比近133天对照", subtitle: "近133个完整日与此前133个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase34 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近133天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling133")
    }

    // MARK: Build 246 睡眠深化三十五期：时长近140天对照 / 深睡占比近140天对照
    @ViewBuilder private var durationRolling140Section: some View {
        SectionHeadline(title: "时长近140天对照", subtitle: "近140个完整日与此前140个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase35 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近140天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照口径不同；每段 140 天（约二十周），比 133 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling140")
    }

    @ViewBuilder private var deepRolling140Section: some View {
        SectionHeadline(title: "深睡占比近140天对照", subtitle: "近140个完整日与此前140个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase35 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近140天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling140")
    }

    // MARK: Build 251 睡眠深化三十六期：时长近147天对照 / 深睡占比近147天对照
    @ViewBuilder private var durationRolling147Section: some View {
        SectionHeadline(title: "时长近147天对照", subtitle: "近147个完整日与此前147个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase36 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近147天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照口径不同；每段 147 天（约二十一周），比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling147")
    }

    @ViewBuilder private var deepRolling147Section: some View {
        SectionHeadline(title: "深睡占比近147天对照", subtitle: "近147个完整日与此前147个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase36 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近147天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling147")
    }

    // MARK: Build 256 睡眠深化三十七期：时长近154天对照 / 深睡占比近154天对照
    @ViewBuilder private var durationRolling154Section: some View {
        SectionHeadline(title: "时长近154天对照", subtitle: "近154个完整日与此前154个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase37 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近154天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照口径不同；每段 154 天（约二十二周），比 147 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling154")
    }

    @ViewBuilder private var deepRolling154Section: some View {
        SectionHeadline(title: "深睡占比近154天对照", subtitle: "近154个完整日与此前154个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase37 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近154天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling154")
    }

    // MARK: Build 261 睡眠深化三十八期：时长近161天对照 / 深睡占比近161天对照
    @ViewBuilder private var durationRolling161Section: some View {
        SectionHeadline(title: "时长近161天对照", subtitle: "近161个完整日与此前161个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                if let report = health.sleepPhase38 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.2).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近161天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照口径不同；每段 161 天（约二十三周），比 154 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(6)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling161")
    }

    @ViewBuilder private var deepRolling161Section: some View {
        SectionHeadline(title: "深睡占比近161天对照", subtitle: "近161个完整日与此前161个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                if let report = health.sleepPhase38 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.2).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近161天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(6)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling161")
    }

    // MARK: Build 266 睡眠深化三十九期：时长近168天对照 / 深睡占比近168天对照
    @ViewBuilder private var durationRolling168Section: some View {
        SectionHeadline(title: "时长近168天对照", subtitle: "近168个完整日与此前168个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                if let report = health.sleepPhase39 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.2).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近168天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照、近161天对照口径不同；每段 168 天（约二十四周），比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(6)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling168")
    }

    @ViewBuilder private var deepRolling168Section: some View {
        SectionHeadline(title: "深睡占比近168天对照", subtitle: "近168个完整日与此前168个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 16) {
                if let report = health.sleepPhase39 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.2).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近168天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(6)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling168")
    }

    // MARK: Build 271 睡眠深化四十期：时长近175天对照 / 深睡占比近175天对照
    @ViewBuilder private var durationRolling175Section: some View {
        SectionHeadline(title: "时长近175天对照", subtitle: "近175个完整日与此前175个完整日主睡眠 · 按醒来日分段")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase40 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.durationLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.durationSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取时长近175天对照")
                }
                Text("滚动对照，今天不进对照，和周历、近30天对照、近7天对照、近14天对照、近21天对照、近28天对照、近35天对照、近42天对照、近49天对照、近56天对照、近63天对照、近70天对照、近77天对照、近84天对照、近91天对照、近98天对照、近105天对照、近112天对照、近119天对照、近126天对照、近133天对照、近140天对照、近147天对照、近154天对照、近161天对照、近168天对照口径不同；每段 175 天（约二十五周），比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近；两段差不判断哪段睡得更好，睡得久不等于睡得好；只由主睡眠时长与深睡占睡着时长比例构成，不是苹果评分。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-duration-rolling175")
    }

    @ViewBuilder private var deepRolling175Section: some View {
        SectionHeadline(title: "深睡占比近175天对照", subtitle: "近175个完整日与此前175个完整日主睡眠 · 深睡占睡着时长")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                if let report = health.sleepPhase40 {
                    ForEach(report.rolling.segments, id: \.label) { segment in
                        Text(segment.deepLineText)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(report.rolling.deepSummaryLine)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                } else if health.sleepCalendarFailed {
                    Text("睡眠历史读取失败，下拉刷新后重试。")
                        .font(.subheadline)
                } else {
                    ProgressView("读取深睡占比近175天对照")
                }
                Text("深睡占比为每夜深睡时长占睡着时长的比例，只统计有分期记录的夜；没有分期记录不等于没有深睡，没记录不等于没睡，没有记录不等于没睡好。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-deep-rolling175")
    }

    @ViewBuilder private var activityWeeklySection: some View {
        SectionHeadline(title: "活动量周趋势", subtitle: "步数完整日口径 · 今天未走完不计")
        HealthCard {
            let result = SleepActivityInsights.activityWeekly(
                steps: health.trends["stepCount"] ?? [], endingAt: Date(), calendar: .current)
            VStack(alignment: .leading, spacing: 17) {
                if let median = result.recentMedianSteps {
                    LabeledContent("最近一周日步数中位", value: "\(Int(median.rounded())) 步")
                    LabeledContent("达到 8000 步", value: "\(result.goalDays) / \(result.recentDays) 个有记录日")
                }
                Text(result.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("步数来自 Apple 健康每日累计；无记录日不按 0 步算，目标 8000 步为参考线不是医嘱。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-activity-weekly")
    }

    @ViewBuilder private var vitalsTrendSection: some View {
        SectionHeadline(title: "夜间体征趋势", subtitle: "最近一周与再前一周的日值中位对比")
        HealthCard {
            VStack(alignment: .leading, spacing: 17) {
                ForEach([("respiratoryRate", "呼吸频率", "次/分", 1),
                         ("oxygenSaturation", "血氧", "%", 0)], id: \.0) { id, name, unit, decimals in
                    Text(SleepActivityInsights.vitalsTrend(
                        points: health.trends[id] ?? [], endingAt: Date(), calendar: .current)
                        .summaryLine(name: name, unit: unit, decimals: decimals))
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("日值口径（每日平均），不是整夜逐时值；只报方向幅度，不作正常或异常判定。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
        }
        .accessibilityIdentifier("sleep-vitals-trend")
    }
}

private struct NightReadingDetail: View {
    let metric: HealthMetric
    @EnvironmentObject private var health: HealthViewModel

    var body: some View {
        List {
            Section("本次睡眠 · 最近记录") {
                if let reading = health.nightReadings[metric.id] {
                    LabeledContent("测量值", value: "\(metric.display(reading.value)) \(reading.unit)")
                    LabeledContent("记录时间", value: reading.recordedAt.formatted(
                        .dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN"))
                    ))
                    LabeledContent("来源", value: reading.source.isEmpty ? "Apple 健康" : "Apple 健康 · \(reading.source)")
                } else if health.failedNightMetricIDs.contains(metric.id) {
                    Text("本次读取失败，请返回睡眠页面并下拉刷新。")
                } else {
                    Text("本次睡眠期间暂无可读取的记录。")
                }
            }
            NavigationLink("查看全部时段的记录与趋势") {
                MetricDetailView(metric: metric)
            }
        }
        .navigationTitle(metric.name)
    }
}
