import SwiftUI
import Charts
import HealthCore

struct HeartView: View {
    @EnvironmentObject private var health: HealthViewModel
    private let metricIDs = ["heartRate", "restingHeartRate", "hrv", "walkingHeartRateAverage",
                             "systolic", "diastolic", "atrialFibrillationBurden", "heartRateRecoveryOneMinute", "vo2Max"]
    private let columns = [GridItem(.flexible(), spacing: 21), GridItem(.flexible(), spacing: 21)]
    private var ecgEntrySubtitle: String {
        let stats = ECGHistoryStatistics.summarize(records: health.ecgs)
        guard let latest = stats.latest else {
            return "最近 90 天没有可读取的心电记录"
        }
        var text = "近 90 天 \(stats.totalCount) 条 · 最新\(latest.classification)"
        if let age = stats.latestAgeText { text += "（\(age)）" }
        return text
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    HStack(spacing: 20) {
                        Image(systemName: "heart.fill").font(.largeTitle)
                            .foregroundStyle(HealthTheme.coral)
                            .frame(width: 88, height: 88)
                            .background(HealthTheme.coral.opacity(0.24), in: RoundedRectangle(cornerRadius: 30))
                            .overlay(RoundedRectangle(cornerRadius: 30)
                                .stroke(HealthTheme.coral.opacity(0.34), lineWidth: 1))
                            .shadow(color: HealthTheme.coral.opacity(0.30), radius: 24, y: 12)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 9) {
                            Text("心脏健康").font(.system(.title, design: .rounded).weight(.bold)).tracking(-0.8).foregroundStyle(HealthTheme.ink)
                                .accessibilityAddTraits(.isHeader)
                            Text("理解变化，不由单次数值推断疾病")
                                .fixedSize(horizontal: false, vertical: true)
                                .lineSpacing(7)
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                        }
                    }
                    NavigationLink {
                        ECGCenterView()
                    } label: {
                        HealthCard {
                            HStack(alignment: .center, spacing: 18) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.title2)
                                    .foregroundStyle(HealthTheme.coral)
                                    .frame(width: 60, height: 60)
                                    .background(HealthTheme.coral.opacity(0.22), in: RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20)
                                        .stroke(HealthTheme.coral.opacity(0.32), lineWidth: 1))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("心电中心").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                                        .foregroundStyle(HealthTheme.ink)
                                    Text(ecgEntrySubtitle)
                                        .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(HealthTheme.muted)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("ecg-center-entry")
                    NavigationLink {
                        PulseCenterView()
                    } label: {
                        HealthCard {
                            HStack(alignment: .center, spacing: 18) {
                                Image(systemName: "waveform")
                                    .font(.title2)
                                    .foregroundStyle(HealthTheme.teal)
                                    .frame(width: 60, height: 60)
                                    .background(HealthTheme.teal.opacity(0.22), in: RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20)
                                        .stroke(HealthTheme.teal.opacity(0.32), lineWidth: 1))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 7) {
                                    Text("把脉中心").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                                        .foregroundStyle(HealthTheme.ink)
                                    Text("极简把脉 · 详细结果与保养方案")
                                        .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(HealthTheme.muted)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("ppg-heart-entry")
                    NavigationLink {
                        CardiovascularRecoveryView()
                    } label: {
                        HealthCard {
                            HStack(alignment: .center, spacing: 18) {
                                Image(systemName: "heart.circle")
                                    .font(.title2)
                                    .foregroundStyle(HealthTheme.coral)
                                    .frame(width: 60, height: 60)
                                    .background(HealthTheme.coral.opacity(0.22), in: RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20)
                                        .stroke(HealthTheme.coral.opacity(0.32), lineWidth: 1))
                                    .accessibilityHidden(true)
                                Text("心血管恢复").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                                    .foregroundStyle(HealthTheme.ink)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(HealthTheme.muted)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cardiovascular-recovery-entry")
                    NavigationLink {
                        AutonomicRecoveryView()
                    } label: {
                        HealthCard {
                            HStack(alignment: .center, spacing: 18) {
                                Image(systemName: "waveform.path.ecg")
                                    .font(.title2)
                                    .foregroundStyle(HealthTheme.teal)
                                    .frame(width: 60, height: 60)
                                    .background(HealthTheme.teal.opacity(0.22), in: RoundedRectangle(cornerRadius: 20))
                                    .overlay(RoundedRectangle(cornerRadius: 20)
                                        .stroke(HealthTheme.teal.opacity(0.32), lineWidth: 1))
                                    .accessibilityHidden(true)
                                Text("恢复基线").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                                    .foregroundStyle(HealthTheme.ink)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(HealthTheme.muted)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("autonomic-recovery-entry")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 18) {
                            Label("高血压通知基线", systemImage: "bell.badge")
                                .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                            Text(HypertensionBaseline.status().headline)
                                .font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.8).foregroundStyle(HealthTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .lineSpacing(7)
                            Text(HypertensionBaseline.status().detailText)
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                            Text("2026 年 11 月 16 日已开通；HealthKit 不提供基线进度，以上按开通日期估算，实际以手表系统为准。")
                                .font(.footnote).foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .accessibilityIdentifier("hypertension-baseline-card")
                    heartRateBandsCard
                    heartDeepeningCard
                    heartDeepeningPhase2Card
                    heartDeepeningPhase3Card
                    heartDeepeningPhase4Card
                    heartDeepeningPhase5Card
                    heartDeepeningPhase6Card
                    heartDeepeningPhase7Card
                    heartDeepeningPhase8Card
                    heartDeepeningPhase9Card
                    heartDeepeningPhase10Card
                    heartDeepeningPhase11Card
                    heartDeepeningPhase12Card
                    heartDeepeningPhase13Card
                    heartDeepeningPhase14Card
                    heartDeepeningPhase15Card
                    heartDeepeningPhase16Card
                    heartDeepeningPhase17Card
                    heartDeepeningPhase18Card
                    heartDeepeningPhase19Card
                    heartDeepeningPhase20Card
                    heartDeepeningPhase21Card
                    heartDeepeningPhase22Card
                    heartDeepeningPhase23Card
                    heartDeepeningPhase24Card
                    heartDeepeningPhase25Card
                    heartDeepeningPhase26Card
                    heartDeepeningPhase27Card
                    heartDeepeningPhase28Card
                    heartDeepeningPhase29Card
                    heartDeepeningPhase30Card
                    heartDeepeningPhase31Card
                    heartDeepeningPhase32Card
                    heartDeepeningPhase33Card
                    heartDeepeningPhase34Card
                    heartDeepeningPhase35Card
                    heartDeepeningPhase36Card
                    heartDeepeningPhase37Card
                    heartDeepeningPhase38Card
                    heartDeepeningPhase39Card
                    heartDeepeningPhase40Card
                    SectionHeadline(title: "心血管指标", subtitle: "可点击任意指标查看来源与历史")
                    LazyVGrid(columns: columns, spacing: 21) {
                        ForEach(metricIDs, id: \.self) { id in
                            if let metric = HealthCatalog.byID[id] {
                                NavigationLink { MetricDetailView(metric: metric) } label: {
                                    MetricTile(metric: metric, reading: health.readings[id])
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    SectionHeadline(title: "系统心率提醒", subtitle: "苹果系统已产生的通知记录")
                    if health.heartEvents.isEmpty {
                        HealthCard { EmptyHealthState(title: "没有可读取的通知记录",
                                                     detail: "可能尚未发生通知、未授权，或设备/地区不支持。", symbol: "bell.slash") }
                    } else {
                        HealthCard {
                            VStack(spacing: 20) {
                                ForEach(health.heartEvents) { event in
                                    HStack(spacing: 16) {
                                        Image(systemName: "bell.badge.fill")
                                            .foregroundStyle(HealthTheme.amber)
                                            .frame(width: 46, height: 46)
                                            .background(HealthTheme.amber.opacity(0.22), in: RoundedRectangle(cornerRadius: 16))
                                            .overlay(RoundedRectangle(cornerRadius: 16)
                                                .stroke(HealthTheme.amber.opacity(0.32), lineWidth: 1))
                                            .accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 7) {
                                            Text(event.type).font(.subheadline.weight(.medium))
                                            Text(ChineseDateTime.full(event.date)).font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                        }
                                        Spacer()
                                    }
                                    if event.id != health.heartEvents.last?.id { Divider().opacity(0.22) }
                                }
                            }
                        }
                    }
                    Text("本页仅展示授权的历史记录。无法自行启动苹果系统 ECG 采集，也不对 ECG 进行疾病诊断。")
                        .font(.footnote).foregroundStyle(HealthTheme.muted)
                }.padding(26)
                .lineSpacing(7)
                .monospacedDigit()
            }
            .background(HealthTheme.canvas.ignoresSafeArea())
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .navigationTitle("心脏")
            .refreshable { await health.refresh() }
            .task {
                for id in ["heartRate", "heartRateRecoveryOneMinute", "restingHeartRate",
                           "oxygenSaturation", "respiratoryRate",
                           "sleepingWristTemperature"] {
                    if let metric = HealthCatalog.byID[id] {
                        // 恢复心率趋势、静息周历与三/四期周历需 90 天窗，
                        // 其余卡片仍按 30 天口径过滤（分布带在卡内切窗，
                        // 血氧呼吸趋势在 Core 内自切 30 天）。
                        // 五期心率季节趋势与六期年龄分布需近 400 天窗
                        // （心率、血氧）；十期年度需完整覆盖上一自然年，
                        // 心率、血氧扩至 800 天；既有卡片均在 Core/卡内
                        // 自切窗，口径不变。
                        let days = (id == "heartRate"
                                    || id == "oxygenSaturation") ? 800
                            : (id == "heartRateRecoveryOneMinute"
                                    || id == "restingHeartRate"
                                    || id == "heartRate"
                                    || id == "oxygenSaturation"
                                    || id == "respiratoryRate"
                                    || id == "sleepingWristTemperature") ? 90 : 30
                        await health.loadTrend(for: metric, days: days)
                    }
                }
            }
        }
    }

    /// Build 77：落区停留 + 静息心率趋势 + 血氧呼吸趋势。
    /// 全部基于已加载的 30 天日值趋势与最近一夜睡眠窗样本，
    /// 无记录明说，不填零、不套外部阈值。
    private var heartDeepeningCard: some View {
        let dwell = HeartRateZoneDwell.summarize(points: health.trends["heartRate"] ?? [])
        let resting = RestingHeartRateTrend.summarize(
            points: health.trends["restingHeartRate"] ?? [])
        let night = NightVitalsTrend.summarize(
            oxygenPoints: health.trends["oxygenSaturation"] ?? [],
            respiratoryPoints: health.trends["respiratoryRate"] ?? [],
            latestNightOxygen: health.nightReadings["oxygenSaturation"]?.value,
            latestNightRespiratory: health.nightReadings["respiratoryRate"]?.value)
        let trendFailed = ["heartRate", "restingHeartRate", "oxygenSaturation", "respiratoryRate"]
            .contains { health.trendFailedMetricIDs.contains($0) }
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率停留与夜间体征趋势", systemImage: "waveform.path.ecg.rectangle")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("日均心率落区停留（近 30 天）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(dwell.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if dwell.recordedDays > 0 {
                    ForEach(dwell.zones) { zone in
                        HStack(spacing: 16) {
                            Text(zone.label)
                                .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                .frame(minWidth: 76, alignment: .leading)
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(HealthTheme.muted.opacity(0.22))
                                    Capsule()
                                        .fill(HealthTheme.teal.opacity(zone.dayCount > 0 ? 0.9 : 0.15))
                                        .frame(width: max(14, proxy.size.width * zone.share))
                                }
                            }
                            .frame(height: 18)
                            Text(zone.lineText)
                                .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.ink)
                                .frame(minWidth: 150, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("日均心率\(zone.label)次每分，\(zone.lineText)")
                    }
                }
                Divider().opacity(0.22)
                Text("静息心率趋势")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(resting.lineText)
                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Divider().opacity(0.22)
                Text("血氧与呼吸（日均 + 最近一夜）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(night.oxygen.lineText)
                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(night.respiratory.lineText)
                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-card")
    }

    /// Build 82：恢复心率 90 天趋势 + 静息心率 8 周周历。
    /// 基于扩载的 90 天日值趋势，无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase2Card: some View {
        let recoveryTrend = RecoveryHeartRateTrend.summarize(
            points: health.trends["heartRateRecoveryOneMinute"] ?? [])
        let restingCalendar = RestingHeartRateWeeklyCalendar.summarize(
            points: health.trends["restingHeartRate"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRateRecoveryOneMinute")
            || health.trendFailedMetricIDs.contains("restingHeartRate")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("恢复心率趋势与静息周历", systemImage: "heart.text.square")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("恢复心率趋势（近 90 天）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(recoveryTrend.lineText)
                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Divider().opacity(0.22)
                Text("静息心率周历（最近 8 周）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(restingCalendar.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if restingCalendar.weeksWithData > 0 {
                    ForEach(restingCalendar.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(week.recordedDays > 0
                                             ? HealthTheme.ink : HealthTheme.muted)
                    }
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase2-card")
    }

    /// Build 87：心率区间停留 8 周周历 + 血氧日均周历与最近一夜对照。
    /// 基于扩载的 90 天日值趋势；日均落区按天数计、血氧日均含白天采样，
    /// 无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase3Card: some View {
        let zoneCalendar = HeartRateZoneWeeklyCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenCalendar = OxygenWeeklyCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [],
            latestNightOxygen: health.nightReadings["oxygenSaturation"]?.value)
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("区间停留周历与血氧周历", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率区间停留周历（最近 8 周）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(zoneCalendar.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if zoneCalendar.weeksWithData > 0 {
                    ForEach(zoneCalendar.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(week.recordedDays > 0
                                             ? HealthTheme.ink : HealthTheme.muted)
                    }
                }
                Divider().opacity(0.22)
                Text("血氧周历与最近一夜（最近 8 周）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenCalendar.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if oxygenCalendar.weeksWithData > 0 {
                    ForEach(oxygenCalendar.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(week.recordedDays > 0
                                             ? HealthTheme.ink : HealthTheme.muted)
                    }
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase3-card")
    }

    /// Build 92：呼吸频率日均 8 周周历与最近一夜对照 + 睡眠腕温
    /// 近 28 个完整日趋势。呼吸日均含白天采样、腕温是皮肤表面温度，
    /// 无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase4Card: some View {
        let respiratoryCalendar = RespiratoryWeeklyCalendar.summarize(
            points: health.trends["respiratoryRate"] ?? [],
            latestNightRespiratory: health.nightReadings["respiratoryRate"]?.value)
        let wristTrend = WristTemperatureTrend.summarize(
            points: health.trends["sleepingWristTemperature"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("respiratoryRate")
            || health.trendFailedMetricIDs.contains("sleepingWristTemperature")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("呼吸周历与腕温趋势", systemImage: "lungs")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("呼吸周历与最近一夜（最近 8 周）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(respiratoryCalendar.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if respiratoryCalendar.weeksWithData > 0 {
                    ForEach(respiratoryCalendar.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(week.recordedDays > 0
                                             ? HealthTheme.ink : HealthTheme.muted)
                    }
                }
                Divider().opacity(0.22)
                Text("睡眠腕温趋势（近 28 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(wristTrend.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase4-card")
    }

    /// Build 97：心率日均五季季节趋势 + 血氧完整周周历。
    /// 日均含活动/白天采样，无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase5Card: some View {
        let seasonal = HeartRateSeasonalTrend.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenWeeks = OxygenCompleteWeekCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率季节趋势与血氧周历", systemImage: "calendar")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率季节趋势（最近五季）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(seasonal.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(seasonal.seasons.reversed()) { season in
                    Text(season.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(season.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧完整周周历（最近 8 个完整周）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenWeeks.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenWeeks.weeks.reversed()) { week in
                    Text(week.lineText(calendar: .current))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(week.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase5-card")
    }

    /// Build 102：心率与血氧日均按记录年龄四档分布。
    /// 年龄只说明记录新不新，日均含活动/白天采样，无记录明说，
    /// 不填零、不套外部阈值。
    private var heartDeepeningPhase6Card: some View {
        let heartRateAge = HeartRateAgeDistribution.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenAge = OxygenAgeDistribution.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧年龄分布", systemImage: "clock.arrow.circlepath")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率年龄分布（近 400 天）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateAge.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateAge.buckets) { bucket in
                    Text(bucket.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(bucket.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧年龄分布（近 400 天）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenAge.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenAge.buckets) { bucket in
                    Text(bucket.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(bucket.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase6-card")
    }

    /// Build 107：心率与血氧日均周历（工作日/周末拆分）。
    /// 只算完整日，本周至今不与整周比；日均含活动/白天采样，
    /// 无记录明说，不填零、不套外部阈值。复用已扩载 400 天趋势。
    private var heartDeepeningPhase7Card: some View {
        let heartRateWeeks = HeartRateWeeklySplitCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenWeeks = OxygenWeeklySplitCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧周历", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率周历（最近 8 个完整周 + 本周至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateWeeks.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateWeeks.weeks.reversed()) { week in
                    Text(week.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(week.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧周历（最近 8 个完整周 + 本周至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenWeeks.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenWeeks.weeks.reversed()) { week in
                    Text(week.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(week.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase7-card")
    }

    /// Build 112：心率与血氧日均月历（上下半月拆分）。
    /// 只算完整日，本月至今不与整月比；日均含活动/白天采样，
    /// 无记录明说，不填零、不套外部阈值。复用已扩载 400 天趋势。
    private var heartDeepeningPhase8Card: some View {
        let heartRateMonths = HeartRateMonthlySplitCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenMonths = OxygenMonthlySplitCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧月历", systemImage: "calendar")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率月历（最近 6 个完整月 + 本月至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateMonths.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateMonths.months.reversed()) { month in
                    Text(month.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(month.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧月历（最近 6 个完整月 + 本月至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenMonths.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenMonths.months.reversed()) { month in
                    Text(month.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(month.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase8-card")
    }

    /// Build 117：心率与血氧日均季度（季内三月拆分）。
    /// 只算完整日，本季度至今不与整季比；日均含活动/白天采样，
    /// 无记录明说，不填零、不套外部阈值。复用已扩载 400 天趋势。
    private var heartDeepeningPhase9Card: some View {
        let heartRateQuarters = HeartRateQuarterlySplitCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenQuarters = OxygenQuarterlySplitCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧季度", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率季度（最近 3 个完整季度 + 本季度至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateQuarters.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateQuarters.quarters.reversed()) { quarter in
                    Text(quarter.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(quarter.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧季度（最近 3 个完整季度 + 本季度至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenQuarters.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenQuarters.quarters.reversed()) { quarter in
                    Text(quarter.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(quarter.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase9-card")
    }

    /// Build 122：心率与血氧日均年度（年内四季拆分）。
    /// 上一完整自然年 + 本年至今单列不与整年比，只算完整日；
    /// 日均含活动/白天采样，无记录明说，不填零、不套外部阈值。
    /// 心率/血氧趋势扩载 800 天以完整覆盖上一自然年。
    private var heartDeepeningPhase10Card: some View {
        let heartRateYears = HeartRateAnnualSplitCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenYears = OxygenAnnualSplitCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧年度", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率年度（上一完整自然年 + 本年至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateYears.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateYears.years.reversed()) { year in
                    Text(year.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(year.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧年度（上一完整自然年 + 本年至今）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenYears.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenYears.years.reversed()) { year in
                    Text(year.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(year.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase10-card")
    }

    /// Build 127：心率与血氧时段（晨/午/晚/夜，近 90 个完整日）。
    /// 趋势输入为日汇总点、时间戳锚定零点，无时段信息，单列排除
    /// 绝不算夜间；无带时刻记录点时如实显示暂不能判断时段分布，
    /// 不造假分布。无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase11Card: some View {
        let heartRateDayparts = HeartRateDaypartCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenDayparts = OxygenDaypartCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧时段", systemImage: "clock.badge")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率时段（近 90 个完整日，晨/午/晚/夜）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateDayparts.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateDayparts.dayparts) { daypart in
                    Text(daypart.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(daypart.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧时段（近 90 个完整日，晨/午/晚/夜）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenDayparts.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenDayparts.dayparts) { daypart in
                    Text(daypart.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(daypart.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase11-card")
    }

    /// Build 132：心率与血氧工作日周末（近 90 个完整日）。
    /// 日汇总点归日明确，按该日工作日/周末计入；只按星期几分，
    /// 节假日与调休不识别。无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase12Card: some View {
        let heartRateSides = HeartRateWeekdayWeekendCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenSides = OxygenWeekdayWeekendCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧工作日周末", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率工作日周末（近 90 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateSides.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateSides.sides) { side in
                    Text(side.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(side.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧工作日周末（近 90 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenSides.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenSides.sides) { side in
                    Text(side.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(side.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase12-card")
    }

    /// Build 137：心率与血氧星期几（近 90 个完整日）。
    /// 日汇总点归日明确，按该日星期几计入；只按星期几分，
    /// 节假日与调休不识别。无记录明说，不填零、不套外部阈值。
    private var heartDeepeningPhase13Card: some View {
        let heartRateDays = HeartRateWeekdayCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenDays = OxygenWeekdayCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧星期几", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率星期几（近 90 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateDays.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateDays.days) { day in
                    Text(day.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(day.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧星期几（近 90 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenDays.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenDays.days) { day in
                    Text(day.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(day.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase13-card")
    }

    /// Build 142：心率与血氧月份（近 365 个完整日）。
    /// 日汇总点归日明确，按归日所在月份计入，不同年份的
    /// 同月合并；各月天数不同，分母逐月分开。无记录明说，
    /// 不填零、不套外部阈值。
    private var heartDeepeningPhase14Card: some View {
        let heartRateMonths = HeartRateMonthCalendar.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenMonths = OxygenMonthCalendar.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧月份", systemImage: "calendar.badge.clock")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率月份（近 365 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateMonths.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(heartRateMonths.months) { month in
                    Text(month.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(month.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                Divider().opacity(0.22)
                Text("血氧月份（近 365 个完整日）")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenMonths.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                ForEach(oxygenMonths.months) { month in
                    Text(month.lineText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(month.recordedDays > 0
                                         ? HealthTheme.ink : HealthTheme.muted)
                }
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase14-card")
    }

    /// 十五期：近 30 个完整日与此前 30 个完整日滚动对照，
    /// 不按自然月切分；日汇总点按归日所在段计入。任一段
    /// 无记录明说不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase15Card: some View {
        let heartRateRolling = HeartRateRolling30.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling30.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近30天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近30天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近30天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前30天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近30天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近30天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前30天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase15-card")
    }

    /// 十六期：近 7 个完整日与此前 7 个完整日滚动对照，
    /// 不按自然周切分、与十五期近7天对照区分，短窗
    /// 中位数更易被单日左右；日汇总点按归日所在段计入。任一段
    /// 无记录明说不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase16Card: some View {
        let heartRateRolling = HeartRateRolling7.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling7.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近7天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近7天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近7天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前7天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近7天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近7天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前7天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase16-card")
    }


    /// 十七期：近 14 个完整日与此前 14 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天对照区分，
    /// 14 天窗比 7 天稍稳、比 30 天更贴近最近；日汇总点按
    /// 归日所在段计入。任一段无记录明说不能对照，不填零、
    /// 不套外部阈值。
    private var heartDeepeningPhase17Card: some View {
        let heartRateRolling = HeartRateRolling14.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling14.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近14天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近14天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近14天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前14天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近14天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近14天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前14天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase17-card")
    }

    /// 十八期：近 21 个完整日与此前 21 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天对照区分，21 天窗介于 14 天与 30 天
    /// 之间、比 14 天稍稳、比 30 天更贴近最近；日汇总点按
    /// 归日所在段计入。任一段无记录明说不能对照，不填零、
    /// 不套外部阈值。
    private var heartDeepeningPhase18Card: some View {
        let heartRateRolling = HeartRateRolling21.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling21.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近21天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近21天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近21天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前21天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近21天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近21天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前21天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase18-card")
    }

    /// 十九期：近 28 个完整日与此前 28 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天对照区分，28 天窗约四周、
    /// 介于 21 天与 30 天之间、比 21 天稍稳、比 30 天更贴近
    /// 最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase19Card: some View {
        let heartRateRolling = HeartRateRolling28.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling28.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近28天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近28天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近28天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前28天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近28天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近28天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前28天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase19-card")
    }

    /// 二十期：近 35 个完整日与此前 35 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天对照区分，
    /// 35 天窗约五周、长于 28 天与 30 天、比 28 天稍稳、
    /// 比 30 天记录更多但略不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase20Card: some View {
        let heartRateRolling = HeartRateRolling35.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling35.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近35天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近35天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近35天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前35天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近35天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近35天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前35天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase20-card")
    }

    /// 二十一期：近 42 个完整日与此前 42 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天对照区分，
    /// 42 天窗约六周、长于 28 天、30 天与 35 天、比 35 天稍稳、
    /// 比 30 天记录更多但略不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase21Card: some View {
        let heartRateRolling = HeartRateRolling42.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling42.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近42天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近42天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近42天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前42天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近42天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近42天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前42天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase21-card")
    }

    /// 二十二期：近 49 个完整日与此前 49 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天对照区分，
    /// 49 天窗约七周、长于 28 天、30 天、35 天与 42 天、比 42 天稍稳、
    /// 比 30 天记录更多但略不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase22Card: some View {
        let heartRateRolling = HeartRateRolling49.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling49.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近49天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近49天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近49天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前49天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近49天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近49天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前49天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase22-card")
    }

    /// 二十三期：近 56 个完整日与此前 56 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天对照区分，
    /// 56 天窗约八周、长于 28 天、30 天、35 天、42 天与 49 天、比 49 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase23Card: some View {
        let heartRateRolling = HeartRateRolling56.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling56.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近56天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近56天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近56天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前56天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近56天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近56天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前56天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase23-card")
    }

    /// 二十四期：近 63 个完整日与此前 63 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天对照区分，
    /// 63 天窗约九周、长于 28 天、30 天、35 天、42 天、49 天与 56 天、比 56 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase24Card: some View {
        let heartRateRolling = HeartRateRolling63.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling63.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近63天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近63天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近63天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前63天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近63天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近63天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前63天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase24-card")
    }

    /// 二十五期：近 70 个完整日与此前 70 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近70天对照区分，
    /// 70 天窗约十周、长于 28 天、30 天、35 天、42 天、49 天、56 天与 63 天、比 63 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase25Card: some View {
        let heartRateRolling = HeartRateRolling70.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling70.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近70天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近70天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近70天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前70天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近70天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近70天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前70天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase25-card")
    }

    /// 二十六期：近 77 个完整日与此前 77 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天对照区分，
    /// 77 天窗约十一周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天与 70 天、比 70 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase26Card: some View {
        let heartRateRolling = HeartRateRolling77.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling77.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近77天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近77天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近77天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前77天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近77天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近77天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前77天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase26-card")
    }

    /// 二十七期：近 84 个完整日与此前 84 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照区分，
    /// 84 天窗约十二周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天与 77 天、比 77 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase27Card: some View {
        let heartRateRolling = HeartRateRolling84.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling84.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近84天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近84天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近84天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前84天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近84天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近84天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前84天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase27-card")
    }

    /// 二十八期：近 91 个完整日与此前 91 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照区分，
    /// 91 天窗约十三周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天与 84 天、比 84 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase28Card: some View {
        let heartRateRolling = HeartRateRolling91.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling91.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近91天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近91天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近91天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前91天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近91天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近91天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前91天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase28-card")
    }

    /// 二十九期：近 98 个完整日与此前 98 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照区分，
    /// 98 天窗约十四周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天与 91 天、比 91 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase29Card: some View {
        let heartRateRolling = HeartRateRolling98.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling98.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近98天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近98天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近98天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前98天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近98天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近98天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前98天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase29-card")
    }

    /// 三十期：近 105 个完整日与此前 105 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照区分，
    /// 105 天窗约十五周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天与 98 天、比 98 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase30Card: some View {
        let heartRateRolling = HeartRateRolling105.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling105.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近105天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近105天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近105天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前105天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近105天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近105天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前105天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase30-card")
    }

    /// 三十一期：近 112 个完整日与此前 112 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照区分，
    /// 112 天窗约十六周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天与 105 天、比 105 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase31Card: some View {
        let heartRateRolling = HeartRateRolling112.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling112.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近112天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近112天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近112天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前112天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近112天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近112天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前112天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase31-card")
    }

    /// 三十二期：近 119 个完整日与此前 119 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照区分，
    /// 119 天窗约十七周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天与 112 天、比 112 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase32Card: some View {
        let heartRateRolling = HeartRateRolling119.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling119.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近119天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近119天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近119天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前119天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近119天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近119天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前119天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase32-card")
    }

    /// 三十三期：近 126 个完整日与此前 126 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照区分，
    /// 126 天窗约十八周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天与 119 天、比 119 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase33Card: some View {
        let heartRateRolling = HeartRateRolling126.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling126.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近126天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近126天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近126天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前126天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近126天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近126天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前126天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase33-card")
    }

    /// 三十四期：近 133 个完整日与此前 133 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照区分，
    /// 133 天窗约十九周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天与 126 天、比 126 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase34Card: some View {
        let heartRateRolling = HeartRateRolling133.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling133.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近133天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近133天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近133天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前133天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近133天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近133天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前133天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase34-card")
    }

    /// 三十五期：近 140 个完整日与此前 140 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照区分，
    /// 140 天窗约二十周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天与 133 天、比 133 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase35Card: some View {
        let heartRateRolling = HeartRateRolling140.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling140.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近140天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近140天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近140天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前140天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近140天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近140天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前140天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase35-card")
    }

    /// 三十六期：近 147 个完整日与此前 147 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照区分，
    /// 147 天窗约二十一周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天与 140 天、比 140 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase36Card: some View {
        let heartRateRolling = HeartRateRolling147.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling147.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近147天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近147天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近147天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前147天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近147天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近147天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前147天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase36-card")
    }

    /// 三十七期：近 154 个完整日与此前 154 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照区分，
    /// 154 天窗约二十二周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天与 147 天、比 147 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase37Card: some View {
        let heartRateRolling = HeartRateRolling154.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling154.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近154天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近154天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近154天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前154天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近154天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近154天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前154天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase37-card")
    }

    /// 三十八期：近 161 个完整日与此前 161 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照区分，
    /// 161 天窗约二十三周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天与 154 天、比 154 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase38Card: some View {
        let heartRateRolling = HeartRateRolling161.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling161.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近161天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近161天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近161天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前161天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近161天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近161天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前161天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase38-card")
    }

    /// 三十九期：近 168 个完整日与此前 168 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照区分，
    /// 168 天窗约二十四周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天与 161 天、比 161 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase39Card: some View {
        let heartRateRolling = HeartRateRolling168.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling168.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近168天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近168天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近168天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前168天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近168天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近168天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前168天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase39-card")
    }

    /// 四十期：近 175 个完整日与此前 175 个完整日滚动对照，
    /// 不按自然周切分、与十五期近30天、十六期近7天、
    /// 十七期近14天、十八期近21天、十九期近28天、二十期近35天、二十一期近42天、二十二期近49天、二十三期近56天、二十四期近63天、二十五期近70天、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照区分，
    /// 175 天窗约二十五周、长于 28 天、30 天、35 天、42 天、49 天、56 天、63 天、70 天、77 天、84 天、91 天、98 天、105 天、112 天、119 天、126 天、133 天、140 天、147 天、154 天、161 天与 168 天、比 168 天稍稳、
    /// 比 30 天记录更多但更不贴近最近；日汇总点按归日所在段计入。任一段无记录明说
    /// 不能对照，不填零、不套外部阈值。
    private var heartDeepeningPhase40Card: some View {
        let heartRateRolling = HeartRateRolling175.summarize(
            points: health.trends["heartRate"] ?? [])
        let oxygenRolling = OxygenRolling175.summarize(
            points: health.trends["oxygenSaturation"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("oxygenSaturation")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("心率与血氧近175天对照",
                      systemImage: "arrow.left.arrow.right")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text("心率近175天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(heartRateRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(heartRateRolling.recent.lineText(label: "近175天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(heartRateRolling.prior.lineText(label: "此前175天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(heartRateRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Divider().opacity(0.22)
                Text("血氧近175天对照")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(oxygenRolling.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                Text(oxygenRolling.recent.lineText(label: "近175天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.recent.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                Text(oxygenRolling.prior.lineText(label: "此前175天"))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(oxygenRolling.prior.recordedDays > 0
                                     ? HealthTheme.ink : HealthTheme.muted)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-deepening-phase40-card")
    }

    /// 日均心率分布带（30 天）+ 恢复心率小结（随扩载为 90 天记录）：只用已加载的日值趋势，
    /// 无记录明说，不填零、不套外部阈值。
    private var heartRateBandsCard: some View {
        // 心率趋势已扩载 90 天供三期周历，分布带仍只看近 30 天。
        let bandsStart = Calendar.current.date(
            byAdding: .day, value: -29,
            to: Calendar.current.startOfDay(for: Date())) ?? Date()
        let bands = DailyHeartRateBands.summarize(
            points: (health.trends["heartRate"] ?? [])
                .filter { $0.recordedAt >= bandsStart })
        let recovery = HeartRateRecoverySummary.summarize(
            points: health.trends["heartRateRecoveryOneMinute"] ?? [])
        let trendFailed = health.trendFailedMetricIDs.contains("heartRate")
            || health.trendFailedMetricIDs.contains("heartRateRecoveryOneMinute")
        return HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                Label("日均心率分布与恢复心率", systemImage: "chart.bar.fill")
                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                Text(bands.summaryLine)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if bands.recordedDays > 0 {
                    ForEach(bands.bands) { band in
                        HStack(spacing: 16) {
                            Text(band.label)
                                .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                .frame(minWidth: 76, alignment: .leading)
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(HealthTheme.muted.opacity(0.22))
                                    Capsule()
                                        .fill(HealthTheme.coral.opacity(band.dayCount > 0 ? 0.9 : 0.15))
                                        .frame(width: max(14, proxy.size.width * band.share))
                                }
                            }
                            .frame(height: 18)
                            Text(band.lineText)
                                .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.ink)
                                .frame(minWidth: 92, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("日均心率\(band.label)次每分，\(band.lineText)")
                    }
                }
                Divider().opacity(0.22)
                Text("运动后 1 分钟恢复心率")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).tracking(-0.3).foregroundStyle(HealthTheme.ink)
                Text(recovery.lineText)
                    .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(7)
                if trendFailed {
                    Text("本次趋势读取失败，以上为此前已加载的数据，可能已过期。")
                        .font(.footnote).foregroundStyle(HealthTheme.amber)
                }
            }
        }
        .accessibilityIdentifier("heart-rate-bands-card")
    }
}

struct ECGDetailView: View {
    let ecg: ECGSummary
    @EnvironmentObject private var health: HealthViewModel
    @State private var trace: ECGWaveform?
    @State private var loading = true
    @State private var readFailed = false
    @State private var latestPulseRate: Double?
    @State private var latestPulseDate: Date?

    private func pulseComparison(avg: Double, pulse: Double) -> ECGPulseComparison? {
        ECGPulseComparison.compare(ecgRate: avg, ecgDate: ecg.recordedAt,
                                   pulseRate: pulse, pulseDate: latestPulseDate ?? ecg.recordedAt)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HealthCard {
                    VStack(alignment: .leading, spacing: 18) {
                        HealthPill(title: "只读记录", icon: "lock.fill", tint: HealthTheme.coral)
                        LabeledContent("记录来源", value: ecg.source ?? "未提供")
                        HStack(alignment: .firstTextBaseline, spacing: 15) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Apple 系统分类").font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                Text(ecg.classification).font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit()).tracking(-0.8).foregroundStyle(HealthTheme.ink)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("平均心率").font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                                Text(ecg.averageHeartRate.map { String(Int($0.rounded())) + " 次/分" } ?? "未提供")
                                    .font(.system(.title2, design: .rounded).weight(.bold).monospacedDigit()).tracking(-0.8).foregroundStyle(HealthTheme.ink)
                            }
                        }
                        if let avg = ecg.averageHeartRate, let pulse = latestPulseRate,
                           let comparison = pulseComparison(avg: avg, pulse: pulse) {
                            LabeledContent("与最近把脉差值", value: comparison.differenceText)
                            Text("最近把脉 \(Int(pulse.rounded())) 次/分" +
                                 (latestPulseDate.map { " · " + ChineseDateTime.full($0) } ?? "") +
                                 "。\(comparison.noteText)")
                                .font(.footnote).foregroundStyle(HealthTheme.muted)
                                .accessibilityIdentifier("ecg-pulse-difference")
                        }
                        Text(ecg.recordedAt.formatted(.dateTime.year().month().day().hour().minute().second().locale(Locale(identifier: "zh_CN"))))
                            .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
                        if let seconds = ecg.duration {
                            LabeledContent("记录时长", value: "\(seconds.formatted(.number.precision(.fractionLength(1)))) 秒")
                        }
                    }
                }
                HealthCard {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("ECG 波形").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                        if loading {
                            ProgressView("读取心电信号…").frame(maxWidth: .infinity, minHeight: 216)
                        } else if readFailed {
                            EmptyHealthState(title: "读取 ECG 波形失败", detail: "请检查健康访问或记录的采样时间，再打开此记录。")
                        } else if let trace {
                            ECGTracePlot(trace: trace)
                        } else {
                            EmptyHealthState(title: "没有可读取的波形", detail: "检查 HealthKit ECG 读取授权和原始数据可用性。")
                        }
                    }
                }
                if let trace, trace.samples.count >= 2 {
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            NavigationLink {
                                ECGResearchRulerView(record: ecg, trace: trace)
                            } label: {
                                Label("心电测量标尺", systemImage: "ruler")
                                    .font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35)
                            }
                            .accessibilityIdentifier("ecg-research-ruler-entry")
                            Text("基于本次原始心电记录手动测量时间差与电压差；候选峰及间期仅供实验观察，不是疾病诊断。")
                                .font(.footnote).foregroundStyle(HealthTheme.muted)
                        }
                    }
                }
                if let trace {
                    let report = ecg.report(trace: trace, timeZone: .current)
                    DisclosureGroup("本地心电记录摘要") {
                        VStack(alignment: .leading, spacing: 15) {
                            Text(report).textSelection(.enabled)
                            ShareLink(item: report) { Label("分享文字摘要", systemImage: "square.and.arrow.up") }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Text("心电波形来自 Apple 健康中已保存的 ECG 记录；本应用不能发起新检测。任何异常应由有资质的医疗专业人员结合症状判断。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }.padding(26)
                .lineSpacing(7)
                .monospacedDigit()
        }
        .background(HealthTheme.canvas.ignoresSafeArea())
        .navigationTitle("ECG 详情")
        .task(id: ecg.id) {
            if let latest = try? PulseLocalArchive.load().entries
                .max(by: { $0.optical.end < $1.optical.end }) {
                latestPulseRate = latest.optical.rate
                latestPulseDate = latest.optical.end
            }
            loading = true
            trace = nil
            readFailed = false
            do {
                let result = try await health.ecgWaveform(for: ecg.id)
                guard !Task.isCancelled else { return }
                trace = result
            } catch {
                guard !Task.isCancelled else { return }
                readFailed = true
            }
            loading = false
        }
    }
}

private struct ECGTracePlot: View {
    let trace: ECGWaveform
    @State private var windowSeconds: Double = 30
    @State private var offset: Double = 0
    @State private var dragStartOffset: Double?

    var body: some View {
        let first = trace.samples.first?.seconds ?? 0
        let last = trace.samples.last?.seconds ?? first
        let duration = max(0.001, last - first)
        let window = min(windowSeconds, duration)
        let zoom = window < duration - 0.001
        let start = first + min(max(0, offset), max(0, duration - window))
        let visible = zoom ? trace.segments(in: start...(start + window)) : trace.segments
        if duration > 2.5 {
            Picker("波形窗口", selection: $windowSeconds) {
                Text("全程").tag(30.0)
                Text("10 秒").tag(10.0)
                Text("5 秒").tag(5.0)
                Text("2.5 秒").tag(2.5)
            }.pickerStyle(.segmented)
            .tint(HealthTheme.coral)
            if zoom {
                Slider(value: $offset, in: 0...(duration - window))
                    .tint(HealthTheme.coral)
                    .accessibilityLabel("波形起始秒数")
                Text("显示 \(start, specifier: "%.1f") 至 \(start + window, specifier: "%.1f") 秒 · 双指缩放、拖动平移")
                    .font(.caption.monospacedDigit())
            }
        }
        if visible.isEmpty {
            Text("此范围缺少可绘制的连续波形。")
        } else {
            Chart {
                ForEach(visible) { segment in
                    ForEach(segment.points) { point in
                        if segment.points.count == 1 {
                            PointMark(x: .value("时间 / 秒", point.seconds),
                                      y: .value("电压 / mV", point.millivolts))
                                .symbolSize(80)
                        } else {
                            LineMark(x: .value("时间 / 秒", point.seconds),
                                     y: .value("电压 / mV", point.millivolts),
                                     series: .value("连续片段", segment.id))
                                .lineStyle(StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
            }
            .chartXScale(domain: zoom ? start...(start + window) : first...max(last, first + 0.001))
            .foregroundStyle(HealthTheme.coral)
            .frame(height: 288)
            .accessibilityHidden(true)
            .gesture(MagnificationGesture().onEnded { scale in
                guard scale > 0 else { return }
                windowSeconds = min(30, max(2.5, windowSeconds / Double(scale)))
            })
            .simultaneousGesture(DragGesture().onChanged { value in
                if dragStartOffset == nil { dragStartOffset = offset }
                let secondsPerPoint = window / 320
                offset = min(max(0, (dragStartOffset ?? offset) - Double(value.translation.width) * secondsPerPoint),
                             max(0, duration - window))
            }.onEnded { _ in dragStartOffset = nil })
        }
        Text("原始采样 \(trace.samples.count) 点 · 时间间断 \(trace.gapCount) 处")
            .font(.caption.monospacedDigit()).foregroundStyle(HealthTheme.muted)
    }
}

struct MetricDetailView: View {
    let metric: HealthMetric
    @EnvironmentObject private var health: HealthViewModel
    @State private var selectedDays = 30
    @State private var dailyListExpanded = false
    private let ranges = [7, 30, 90]

    private var points: [TrendPoint] { health.trends[metric.id] ?? [] }
    /// The most recent `loadTrend` failed while older points are still held.
    /// Only then is the retained data shown as stale, with its old window.
    private var isTrendStale: Bool {
        health.trendFailedMetricIDs.contains(metric.id) && !points.isEmpty
    }
    /// The window the points on screen were actually loaded for. A failed
    /// reload keeps the previous window's view instead of presenting it as
    /// the newly requested window.
    private var displayedDays: Int {
        if isTrendStale, let oldDays = health.trendWindowDays[metric.id] {
            return oldDays
        }
        return selectedDays
    }
    /// The single entry point for trend data: DailyTrendProfile drops
    /// future samples and splits the window into gap-free runs.
    private var profile: DailyTrendProfile {
        DailyTrendProfile(points: points, end: .now)
    }
    private var trendRuns: [[TrendPoint]] { profile.runs(days: displayedDays) }
    private var trendPoints: [TrendPoint] { trendRuns.flatMap { $0 } }
    private var baseline: BaselineSummary {
        BaselineAnalyzer.summarize(points: trendPoints, now: .now, windowDays: displayedDays)
    }
    private var lastTrendDate: Date? { trendPoints.map(\.recordedAt).max() }
    /// Stale notice, shown only when this load failed and older points exist.
    /// It carries the old window and the last recorded date.
    private var staleNotice: String? {
        guard isTrendStale, let lastDate = lastTrendDate else { return nil }
        let last = lastDate.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN")))
        if displayedDays == selectedDays {
            return "本次刷新失败，显示的是之前加载的近\(displayedDays)天数据，最后记录\(last)。"
        }
        return "本次刷新失败，显示的是之前加载的近\(displayedDays)天数据，最后记录\(last)；当前选择的近\(selectedDays)天未能加载。"
    }

    private struct DailyRow: Identifiable {
        let date: Date
        let value: Double?
        var id: Date { date }
    }
    private struct DailySection: Identifiable {
        let id = UUID()
        let hasValue: Bool
        let rows: [DailyRow]
    }
    /// Days in the displayed window, grouped into gap-free runs and the
    /// missing-day blocks between them, oldest first. This is what
    /// VoiceOver reads, so it matches the chart exactly.
    private var dailySections: [DailySection] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let values = Dictionary(
            uniqueKeysWithValues: trendPoints.map { (calendar.startOfDay(for: $0.recordedAt), $0.value) }
        )
        var sections: [DailySection] = []
        var currentRows: [DailyRow] = []
        var currentHasValue: Bool?
        for offset in (1 - displayedDays)...0 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let value = values[date]
            if currentHasValue != (value != nil) {
                if let hasValue = currentHasValue, !currentRows.isEmpty {
                    sections.append(DailySection(hasValue: hasValue, rows: currentRows))
                    currentRows = []
                }
                currentHasValue = value != nil
            }
            currentRows.append(DailyRow(date: date, value: value))
        }
        if let hasValue = currentHasValue, !currentRows.isEmpty {
            sections.append(DailySection(hasValue: hasValue, rows: currentRows))
        }
        return sections
    }

    private func formattedValue(_ value: Double) -> String {
        metric.unitText.isEmpty
            ? String(format: "%.1f", value)
            : String(format: "%.1f %@", value, metric.unitText)
    }

    private func dailySectionTitle(for section: DailySection) -> String {
        guard let first = section.rows.first?.date, let last = section.rows.last?.date else { return "" }
        let start = first.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
        if first == last {
            return section.hasValue ? "连续记录 \(start)" : "无记录 \(start)"
        }
        let end = last.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
        return section.hasValue ? "连续记录 \(start)至\(end)" : "无记录 \(start)至\(end)"
    }

    private func dailyRowAccessibilityLabel(for row: DailyRow) -> String {
        let date = row.date.formatted(.dateTime.year().month().day().locale(Locale(identifier: "zh_CN")))
        if let value = row.value {
            return "\(date)，\(formattedValue(value))"
        }
        return "\(date)，无记录"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                MetricTile(metric: metric, reading: health.readings[metric.id])
                HealthCard {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack {
                            Text("历史趋势").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                            Spacer()
                            Picker("日期范围", selection: $selectedDays) {
                                ForEach(ranges, id: \.self) { days in Text("\(days)天").tag(days) }
                            }
                            .pickerStyle(.menu)
                            .accessibilityLabel("选择历史趋势范围")
                        }
                        if let staleNotice {
                            VStack(alignment: .leading, spacing: 9) {
                                Label("过期数据", systemImage: "exclamationmark.triangle")
                                    .font(.subheadline.bold()).foregroundStyle(HealthTheme.amber)
                                Text(staleNotice)
                                    .font(.footnote).foregroundStyle(HealthTheme.muted)
                                Button("重新加载") {
                                    Task { await health.loadTrend(for: metric, days: selectedDays) }
                                }
                                .font(.footnote.bold())
                            }
                        }
                        if trendPoints.isEmpty {
                            EmptyHealthState(title: "近\(displayedDays)天没有\(metric.name)记录", detail: "可能是手表没戴、没同步，或没授权读取。没有记录不代表身体正常，只是这段时间没数据。", symbol: "chart.xyaxis.line")
                                .frame(minHeight: 216)
                        } else {
                            Chart {
                                ForEach(Array(trendRuns.enumerated()), id: \.offset) { index, run in
                                    ForEach(run) { point in
                                        LineMark(x: .value("日期", point.recordedAt),
                                                 y: .value(metric.name, point.value),
                                                 series: .value("连续记录", index))
                                            .interpolationMethod(.linear)
                                            .lineStyle(StrokeStyle(lineWidth: 3.75, lineCap: .round, lineJoin: .round))
                                            .foregroundStyle(HealthTheme.teal)
                                        PointMark(x: .value("日期", point.recordedAt),
                                                  y: .value(metric.name, point.value))
                                            .symbolSize(80).foregroundStyle(HealthTheme.jade)
                                    }
                                }
                            }.frame(height: 288)
                                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                                .chartYAxisLabel(metric.unitText.isEmpty ? "数值" : metric.unitText)
                                .accessibilityHidden(true)
                            DisclosureGroup("逐日数值", isExpanded: $dailyListExpanded) {
                                VStack(alignment: .leading, spacing: 20) {
                                    ForEach(dailySections) { section in
                                        VStack(alignment: .leading, spacing: 9) {
                                            Text(dailySectionTitle(for: section))
                                                .font(.caption.bold()).foregroundStyle(HealthTheme.muted)
                                            ForEach(section.rows) { row in
                                                HStack {
                                                    Text(row.date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN"))))
                                                    Spacer()
                                                    if let value = row.value {
                                                        Text(formattedValue(value))
                                                    } else {
                                                        Text("无记录").foregroundStyle(HealthTheme.muted)
                                                    }
                                                }
                                                .font(.subheadline)
                                                .accessibilityElement(children: .combine)
                                                .accessibilityLabel(dailyRowAccessibilityLabel(for: row))
                                            }
                                        }
                                    }
                                }
                            }
                            .font(.subheadline)
                        }
                        Text("纵轴单位：\(metric.unitText.isEmpty ? "无量纲" : metric.unitText)；近\(displayedDays)天共 \(trendPoints.count) 天有记录。按自然日汇总可用记录；最新读数与每日平均值可能不同。不同测量来源不一定可直接比较。缺测的日期不连线，图表只连接连续有记录的日期。")
                            .font(.footnote).foregroundStyle(HealthTheme.muted)
                    }
                }
                HealthCard {
                    VStack(alignment: .leading, spacing: 20) {
                        HStack(spacing: 13) {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .foregroundStyle(HealthTheme.teal)
                                .frame(width: 46, height: 46)
                                .background(HealthTheme.teal.opacity(0.22), in: RoundedRectangle(cornerRadius: 16))
                                .overlay(RoundedRectangle(cornerRadius: 16)
                                    .stroke(HealthTheme.teal.opacity(0.32), lineWidth: 1))
                            Text("个人趋势观察").font(.system(.headline, design: .rounded).weight(.bold)).tracking(-0.35).foregroundStyle(HealthTheme.ink)
                        }
                        Text(baseline.direction.rawValue)
                            .font(.system(.title3, design: .rounded).weight(.bold)).tracking(-0.8).foregroundStyle(HealthTheme.ink)
                        if let reference = baseline.baseline, let change = baseline.percentageChange {
                            Text(String(format: "此前 %d 个不同日期的每日汇总基线约为 %.1f %@，最近变化 %+.1f%%。", baseline.uniqueDays, reference, metric.unitText, change * 100))
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                        } else {
                            Text("至少需要 7 个不同日期的历史记录才能计算个人趋势。缺少历史数据时不生成健康评分。")
                                .font(.subheadline).foregroundStyle(HealthTheme.muted)
                        }
                        Text("趋势采用本地统计方法，仅用于健康观察，不是医学参考范围或疾病预警阈值。")
                            .font(.caption2).foregroundStyle(HealthTheme.muted)
                    }
                }
                if let reading = health.readings[metric.id] {
                    HealthCard {
                        VStack(spacing: 15) {
                            LabeledContent("记录来源", value: reading.source)
                            LabeledContent("记录时间", value: ChineseDateTime.full(reading.recordedAt))
                            LabeledContent("数据新鲜度", value: FreshnessEvaluator.evaluate(recordedAt: reading.recordedAt, now: .now, acceptableAge: 24 * 3600).rawValue)
                            LabeledContent("单位", value: metric.unitText.isEmpty ? "无量纲" : metric.unitText)
                            if metric.id == "hrv" {
                                Text("本指标为正常心搏间期的标准差（SDNN，毫秒），与 RMSSD（相邻心搏间期差值的均方根）不同。")
                                    .font(.footnote).foregroundStyle(HealthTheme.muted)
                            }
                        }
                    }
                }
                Text("未授权、系统未测量、或所在地区不支持，均可能造成无数据。请勿据此推断身体正常。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }.padding(26)
                .lineSpacing(7)
                .monospacedDigit()
        }
        .background(HealthTheme.canvas.ignoresSafeArea())
        .navigationTitle(metric.name)
        .task(id: selectedDays) { await health.loadTrend(for: metric, days: selectedDays) }
    }
}
