import SwiftUI
import HealthCore

struct RecordsView: View {
    @EnvironmentObject private var health: HealthViewModel
    @EnvironmentObject private var journal: JournalStore
    @State private var showingMeasurement = false
    @State private var showingJournal = false
    @State private var searchText = ""
    @State private var freshnessFilter: RecordFreshness?
    @State private var journalCategory: JournalEntry.Category?

    private func freshness(of metric: HealthMetric) -> RecordFreshness {
        RecordFreshness.classify(recordedAt: health.readings[metric.id]?.recordedAt, now: Date())
    }

    private func visibleMetrics(in group: MetricGroup) -> [HealthMetric] {
        HealthCatalog.all.filter {
            $0.group == group
                && RecordSearch.metricMatches(query: searchText, id: $0.id, name: $0.name,
                                              unitText: $0.unitText, groupName: group.rawValue)
                && (freshnessFilter == nil || freshness(of: $0) == freshnessFilter)
        }
    }

    private var visibleJournal: [JournalEntry] {
        journal.entries.filter {
            (journalCategory == nil || $0.category == journalCategory)
                && RecordSearch.journalMatches(query: searchText, title: $0.title,
                                               detail: $0.detail, categoryName: $0.category.rawValue)
        }
    }

    private var monthStats: RecordsDeepening.MonthStats {
        RecordsDeepening.monthStats(entries: journal.entries, now: Date())
    }

    private var tagTrends: [RecordsDeepening.TagTrend] {
        RecordsDeepening.tagTrends(entries: journal.entries, now: Date())
    }

    private var completeness: RecordsDeepening.Completeness {
        RecordsDeepening.completeness(
            metricRecordedAts: HealthCatalog.all.map { health.readings[$0.id]?.recordedAt },
            entries: journal.entries, now: Date())
    }

    private var symptomCalendar: RecordsDeepeningPhase2.SymptomMonthCalendar {
        RecordsDeepeningPhase2.symptomMonthCalendar(entries: journal.entries, now: Date())
    }

    private var journalStreak: RecordsDeepeningPhase2.JournalStreak {
        RecordsDeepeningPhase2.journalStreak(entries: journal.entries, now: Date())
    }

    private var medicationPattern: RecordsDeepeningPhase3.MedicationPattern {
        RecordsDeepeningPhase3.medicationPattern(entries: journal.entries, now: Date())
    }

    private var noteLengthTrend: RecordsDeepeningPhase3.NoteLengthTrend {
        RecordsDeepeningPhase3.noteLengthTrend(entries: journal.entries, now: Date())
    }

    private var symptomTimePattern: RecordsDeepeningPhase4.SymptomTimePattern {
        RecordsDeepeningPhase4.symptomTimePattern(entries: journal.entries, now: Date())
    }

    private var journalLengthCalendar: RecordsDeepeningPhase4.JournalLengthCalendar {
        RecordsDeepeningPhase4.journalLengthCalendar(entries: journal.entries, now: Date())
    }

    private var medicationSeasonalTrend: RecordsDeepeningPhase5.MedicationSeasonalTrend {
        RecordsDeepeningPhase5.medicationSeasonalTrend(entries: journal.entries, now: Date())
    }

    private var tagAgeDistribution: RecordsDeepeningPhase5.TagAgeDistribution {
        RecordsDeepeningPhase5.tagAgeDistribution(entries: journal.entries, now: Date())
    }

    private var symptomSeasonalTrend: RecordsDeepeningPhase6.SymptomSeasonalTrend {
        RecordsDeepeningPhase6.symptomSeasonalTrend(entries: journal.entries, now: Date())
    }

    private var journalAgeDistribution: RecordsDeepeningPhase6.JournalAgeDistribution {
        RecordsDeepeningPhase6.journalAgeDistribution(entries: journal.entries, now: Date())
    }

    private var symptomWeeklyCalendar: RecordsDeepeningPhase7.WeeklyCalendar {
        RecordsDeepeningPhase7.symptomWeeklyCalendar(entries: journal.entries, now: Date())
    }

    private var journalWeeklyCalendar: RecordsDeepeningPhase7.WeeklyCalendar {
        RecordsDeepeningPhase7.journalWeeklyCalendar(entries: journal.entries, now: Date())
    }

    private var symptomMonthlyCalendar: RecordsDeepeningPhase8.MonthlyCalendar {
        RecordsDeepeningPhase8.symptomMonthlyCalendar(entries: journal.entries, now: Date())
    }

    private var journalMonthlyCalendar: RecordsDeepeningPhase8.MonthlyCalendar {
        RecordsDeepeningPhase8.journalMonthlyCalendar(entries: journal.entries, now: Date())
    }

    private var symptomQuarterlyCalendar: RecordsDeepeningPhase9.QuarterlyCalendar {
        RecordsDeepeningPhase9.symptomQuarterlyCalendar(entries: journal.entries, now: Date())
    }

    private var journalQuarterlyCalendar: RecordsDeepeningPhase9.QuarterlyCalendar {
        RecordsDeepeningPhase9.journalQuarterlyCalendar(entries: journal.entries, now: Date())
    }

    private var symptomAnnualCalendar: RecordsDeepeningPhase10.AnnualCalendar {
        RecordsDeepeningPhase10.symptomAnnualCalendar(entries: journal.entries, now: Date())
    }

    private var journalAnnualCalendar: RecordsDeepeningPhase10.AnnualCalendar {
        RecordsDeepeningPhase10.journalAnnualCalendar(entries: journal.entries, now: Date())
    }

    private var symptomDaypartCalendar: RecordsDeepeningPhase11.DaypartCalendar {
        RecordsDeepeningPhase11.symptomDaypartCalendar(entries: journal.entries, now: Date())
    }

    private var journalDaypartCalendar: RecordsDeepeningPhase11.DaypartCalendar {
        RecordsDeepeningPhase11.journalDaypartCalendar(entries: journal.entries, now: Date())
    }

    private var symptomWeekdayWeekendCalendar: RecordsDeepeningPhase12.WeekdayWeekendCalendar {
        RecordsDeepeningPhase12.symptomWeekdayWeekendCalendar(entries: journal.entries, now: Date())
    }

    private var journalWeekdayWeekendCalendar: RecordsDeepeningPhase12.WeekdayWeekendCalendar {
        RecordsDeepeningPhase12.journalWeekdayWeekendCalendar(entries: journal.entries, now: Date())
    }

    private var symptomWeekdayCalendar: RecordsDeepeningPhase13.WeekdayCalendar {
        RecordsDeepeningPhase13.symptomWeekdayCalendar(entries: journal.entries, now: Date())
    }

    private var journalWeekdayCalendar: RecordsDeepeningPhase13.WeekdayCalendar {
        RecordsDeepeningPhase13.journalWeekdayCalendar(entries: journal.entries, now: Date())
    }

    private var symptomMonthCalendar: RecordsDeepeningPhase14.MonthCalendar {
        RecordsDeepeningPhase14.symptomMonthCalendar(entries: journal.entries, now: Date())
    }

    private var journalMonthCalendar: RecordsDeepeningPhase14.MonthCalendar {
        RecordsDeepeningPhase14.journalMonthCalendar(entries: journal.entries, now: Date())
    }

    private var symptomRolling30: RecordsDeepeningPhase15.Rolling {
        RecordsDeepeningPhase15.symptomRolling30(entries: journal.entries, now: Date())
    }

    private var journalRolling30: RecordsDeepeningPhase15.Rolling {
        RecordsDeepeningPhase15.journalRolling30(entries: journal.entries, now: Date())
    }

    private var symptomRolling7: RecordsDeepeningPhase16.Rolling {
        RecordsDeepeningPhase16.symptomRolling7(entries: journal.entries, now: Date())
    }

    private var journalRolling7: RecordsDeepeningPhase16.Rolling {
        RecordsDeepeningPhase16.journalRolling7(entries: journal.entries, now: Date())
    }

    private var symptomRolling14: RecordsDeepeningPhase17.Rolling {
        RecordsDeepeningPhase17.symptomRolling14(entries: journal.entries, now: Date())
    }

    private var journalRolling14: RecordsDeepeningPhase17.Rolling {
        RecordsDeepeningPhase17.journalRolling14(entries: journal.entries, now: Date())
    }

    private var symptomRolling21: RecordsDeepeningPhase18.Rolling {
        RecordsDeepeningPhase18.symptomRolling21(entries: journal.entries, now: Date())
    }

    private var journalRolling21: RecordsDeepeningPhase18.Rolling {
        RecordsDeepeningPhase18.journalRolling21(entries: journal.entries, now: Date())
    }

    private var symptomRolling28: RecordsDeepeningPhase19.Rolling {
        RecordsDeepeningPhase19.symptomRolling28(entries: journal.entries, now: Date())
    }

    private var journalRolling28: RecordsDeepeningPhase19.Rolling {
        RecordsDeepeningPhase19.journalRolling28(entries: journal.entries, now: Date())
    }

    private var symptomRolling35: RecordsDeepeningPhase20.Rolling {
        RecordsDeepeningPhase20.symptomRolling35(entries: journal.entries, now: Date())
    }

    private var journalRolling35: RecordsDeepeningPhase20.Rolling {
        RecordsDeepeningPhase20.journalRolling35(entries: journal.entries, now: Date())
    }

    private var symptomRolling42: RecordsDeepeningPhase21.Rolling {
        RecordsDeepeningPhase21.symptomRolling42(entries: journal.entries, now: Date())
    }

    private var journalRolling42: RecordsDeepeningPhase21.Rolling {
        RecordsDeepeningPhase21.journalRolling42(entries: journal.entries, now: Date())
    }

    private var symptomRolling49: RecordsDeepeningPhase22.Rolling {
        RecordsDeepeningPhase22.symptomRolling49(entries: journal.entries, now: Date())
    }

    private var journalRolling49: RecordsDeepeningPhase22.Rolling {
        RecordsDeepeningPhase22.journalRolling49(entries: journal.entries, now: Date())
    }

    private var symptomRolling56: RecordsDeepeningPhase23.Rolling {
        RecordsDeepeningPhase23.symptomRolling56(entries: journal.entries, now: Date())
    }

    private var journalRolling56: RecordsDeepeningPhase23.Rolling {
        RecordsDeepeningPhase23.journalRolling56(entries: journal.entries, now: Date())
    }

    private var symptomRolling63: RecordsDeepeningPhase24.Rolling {
        RecordsDeepeningPhase24.symptomRolling63(entries: journal.entries, now: Date())
    }

    private var journalRolling63: RecordsDeepeningPhase24.Rolling {
        RecordsDeepeningPhase24.journalRolling63(entries: journal.entries, now: Date())
    }

    private var symptomRolling70: RecordsDeepeningPhase25.Rolling {
        RecordsDeepeningPhase25.symptomRolling70(entries: journal.entries, now: Date())
    }

    private var journalRolling70: RecordsDeepeningPhase25.Rolling {
        RecordsDeepeningPhase25.journalRolling70(entries: journal.entries, now: Date())
    }

    private var symptomRolling77: RecordsDeepeningPhase26.Rolling {
        RecordsDeepeningPhase26.symptomRolling77(entries: journal.entries, now: Date())
    }

    private var journalRolling77: RecordsDeepeningPhase26.Rolling {
        RecordsDeepeningPhase26.journalRolling77(entries: journal.entries, now: Date())
    }

    private var symptomRolling84: RecordsDeepeningPhase27.Rolling {
        RecordsDeepeningPhase27.symptomRolling84(entries: journal.entries, now: Date())
    }

    private var journalRolling84: RecordsDeepeningPhase27.Rolling {
        RecordsDeepeningPhase27.journalRolling84(entries: journal.entries, now: Date())
    }

    private var symptomRolling91: RecordsDeepeningPhase28.Rolling {
        RecordsDeepeningPhase28.symptomRolling91(entries: journal.entries, now: Date())
    }

    private var journalRolling91: RecordsDeepeningPhase28.Rolling {
        RecordsDeepeningPhase28.journalRolling91(entries: journal.entries, now: Date())
    }

    private var symptomRolling98: RecordsDeepeningPhase29.Rolling {
        RecordsDeepeningPhase29.symptomRolling98(entries: journal.entries, now: Date())
    }

    private var journalRolling98: RecordsDeepeningPhase29.Rolling {
        RecordsDeepeningPhase29.journalRolling98(entries: journal.entries, now: Date())
    }

    private var symptomRolling105: RecordsDeepeningPhase30.Rolling {
        RecordsDeepeningPhase30.symptomRolling105(entries: journal.entries, now: Date())
    }

    private var journalRolling105: RecordsDeepeningPhase30.Rolling {
        RecordsDeepeningPhase30.journalRolling105(entries: journal.entries, now: Date())
    }

    private var symptomRolling112: RecordsDeepeningPhase31.Rolling {
        RecordsDeepeningPhase31.symptomRolling112(entries: journal.entries, now: Date())
    }

    private var journalRolling112: RecordsDeepeningPhase31.Rolling {
        RecordsDeepeningPhase31.journalRolling112(entries: journal.entries, now: Date())
    }

    private var symptomRolling119: RecordsDeepeningPhase32.Rolling {
        RecordsDeepeningPhase32.symptomRolling119(entries: journal.entries, now: Date())
    }

    private var journalRolling119: RecordsDeepeningPhase32.Rolling {
        RecordsDeepeningPhase32.journalRolling119(entries: journal.entries, now: Date())
    }

    private var symptomRolling126: RecordsDeepeningPhase33.Rolling {
        RecordsDeepeningPhase33.symptomRolling126(entries: journal.entries, now: Date())
    }

    private var journalRolling126: RecordsDeepeningPhase33.Rolling {
        RecordsDeepeningPhase33.journalRolling126(entries: journal.entries, now: Date())
    }

    private var symptomRolling133: RecordsDeepeningPhase34.Rolling {
        RecordsDeepeningPhase34.symptomRolling133(entries: journal.entries, now: Date())
    }

    private var journalRolling133: RecordsDeepeningPhase34.Rolling {
        RecordsDeepeningPhase34.journalRolling133(entries: journal.entries, now: Date())
    }

    private var symptomRolling140: RecordsDeepeningPhase35.Rolling {
        RecordsDeepeningPhase35.symptomRolling140(entries: journal.entries, now: Date())
    }

    private var journalRolling140: RecordsDeepeningPhase35.Rolling {
        RecordsDeepeningPhase35.journalRolling140(entries: journal.entries, now: Date())
    }

    private var symptomRolling147: RecordsDeepeningPhase36.Rolling {
        RecordsDeepeningPhase36.symptomRolling147(entries: journal.entries, now: Date())
    }

    private var journalRolling147: RecordsDeepeningPhase36.Rolling {
        RecordsDeepeningPhase36.journalRolling147(entries: journal.entries, now: Date())
    }

    private var symptomRolling154: RecordsDeepeningPhase37.Rolling {
        RecordsDeepeningPhase37.symptomRolling154(entries: journal.entries, now: Date())
    }

    private var journalRolling154: RecordsDeepeningPhase37.Rolling {
        RecordsDeepeningPhase37.journalRolling154(entries: journal.entries, now: Date())
    }

    private var symptomRolling161: RecordsDeepeningPhase38.Rolling {
        RecordsDeepeningPhase38.symptomRolling161(entries: journal.entries, now: Date())
    }

    private var journalRolling161: RecordsDeepeningPhase38.Rolling {
        RecordsDeepeningPhase38.journalRolling161(entries: journal.entries, now: Date())
    }

    private var symptomRolling168: RecordsDeepeningPhase39.Rolling {
        RecordsDeepeningPhase39.symptomRolling168(entries: journal.entries, now: Date())
    }

    private var journalRolling168: RecordsDeepeningPhase39.Rolling {
        RecordsDeepeningPhase39.journalRolling168(entries: journal.entries, now: Date())
    }

    private var isFiltering: Bool {
        !searchText.isEmpty || freshnessFilter != nil || journalCategory != nil
    }

    /// One semantic hue per metric group, matching the page accents.
    private func groupTint(_ group: MetricGroup) -> Color {
        switch group {
        case .heart: return HealthTheme.heart
        case .breathing: return HealthTheme.sleep
        case .body: return HealthTheme.teal
        case .mobility: return HealthTheme.amber
        case .environment: return HealthTheme.sky
        }
    }

    /// 症状频次月历网格：周一为第一列，格内为日期与当天症状条数；
    /// 未来日期只占位。颜色深浅只表示条数多少，不表示严重程度。
    private var symptomCalendarGrid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 11), count: 7)
        return VStack(spacing: 9) {
            LazyVGrid(columns: columns, spacing: 11) {
                ForEach(["一", "二", "三", "四", "五", "六", "日"], id: \.self) { weekday in
                    Text(weekday).font(.caption.weight(.semibold)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                }
            }
            LazyVGrid(columns: columns, spacing: 11) {
                ForEach(0..<symptomCalendar.leadingBlankCount, id: \.self) { _ in
                    Color.clear.frame(height: 50)
                }
                ForEach(symptomCalendar.days, id: \.day) { day in
                    VStack(spacing: 4) {
                        Text("\(day.day)")
                            .font(.caption.weight(.semibold)).tracking(-0.25).monospacedDigit()
                            .foregroundStyle(day.isFuture ? HealthTheme.muted : .primary)
                        Text(day.count > 0 ? "\(day.count) 条" : " ")
                            .font(.caption2.weight(.medium)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.heart)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 15)
                            .fill(HealthTheme.heart.opacity(
                                day.count == 0 ? 0.05
                                    : min(0.14 + Double(day.count) * 0.12, 0.6)))
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showingMeasurement = true } label: {
                        HStack(spacing: 18) {
                            Image(systemName: "plus.circle.fill")
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15)
                                    .stroke(HealthTheme.teal.opacity(0.30), lineWidth: 1))
                                .foregroundStyle(HealthTheme.teal)
                                .accessibilityHidden(true)
                            Text("录入血压、血糖或体重").font(.system(.headline, design: .rounded, weight: .semibold)).tracking(-0.35)
                        }
                        .padding(.vertical, 9)
                    }
                    Button { showingJournal = true } label: {
                        HStack(spacing: 18) {
                            Image(systemName: "square.and.pencil")
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15)
                                    .stroke(HealthTheme.teal.opacity(0.30), lineWidth: 1))
                                .foregroundStyle(HealthTheme.teal)
                                .accessibilityHidden(true)
                            Text("添加症状、用药或健康笔记").font(.system(.headline, design: .rounded, weight: .semibold)).tracking(-0.35)
                        }
                        .padding(.vertical, 9)
                    }
                } header: {
                    Text("自己记录")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    NavigationLink {
                        PersonalTrendLibrary()
                    } label: {
                        HStack(spacing: 18) {
                            Image(systemName: "chart.xyaxis.line")
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15)
                                    .stroke(HealthTheme.teal.opacity(0.30), lineWidth: 1))
                                .foregroundStyle(HealthTheme.teal)
                                .accessibilityHidden(true)
                            Text("健康趋势卡片").font(.system(.headline, design: .rounded, weight: .semibold)).tracking(-0.35)
                        }
                        .padding(.vertical, 9)
                    }
                }
                Section {
                    Picker("记录新鲜度", selection: $freshnessFilter) {
                        Text("全部指标").tag(RecordFreshness?.none)
                        ForEach(RecordFreshness.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(RecordFreshness?.some(value))
                        }
                    }
                    .accessibilityIdentifier("records-freshness-filter")
                    Picker("日志类别", selection: $journalCategory) {
                        Text("全部日志").tag(JournalEntry.Category?.none)
                        ForEach(JournalEntry.Category.allCases, id: \.self) { value in
                            Text(value.rawValue).tag(JournalEntry.Category?.some(value))
                        }
                    }
                    .accessibilityIdentifier("records-journal-filter")
                    if isFiltering {
                        Text("筛选结果：指标 \(MetricGroup.allCases.reduce(0) { $0 + visibleMetrics(in: $1).count }) 项 · 日志 \(visibleJournal.count) 条。暂无或陈旧不等于正常。")
                            .font(.subheadline.weight(.medium)).tracking(-0.2).foregroundStyle(HealthTheme.muted)
                        Button("清除筛选") {
                            searchText = ""; freshnessFilter = nil; journalCategory = nil
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                } header: {
                    Text("筛选")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 17) {
                        Text(monthStats.detailLine)
                        Text(monthStats.categoryCounts
                            .map { "\($0.category.rawValue) \($0.count) 条" }
                            .joined(separator: " · "))
                            .foregroundStyle(HealthTheme.muted)
                        if tagTrends.isEmpty {
                            Text("还没有标签：在日志标题或详情里写 #头痛、#睡眠 这样的标签，这里会统计近 30 天趋势。")
                                .foregroundStyle(HealthTheme.muted)
                        } else {
                            ForEach(tagTrends, id: \.tag) { trend in
                                Text(trend.detailLine)
                            }
                        }
                        Text(completeness.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening")
                } header: {
                    Text("记录深化")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状频次月历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomCalendar.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        symptomCalendarGrid
                        Text(journalStreak.detailLine)
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase2")
                } header: {
                    Text("记录二期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("用药记录规律").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(medicationPattern.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        Text("笔记字数趋势").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(noteLengthTrend.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        ForEach(noteLengthTrend.completeWeeks.reversed(), id: \.weekStart) { week in
                            Text(week.noteCount > 0
                                 ? "\(week.weekStart.formatted(date: .abbreviated, time: .omitted)) 那周：\(week.noteCount) 条，共 \(week.totalCharacters) 字"
                                 : "\(week.weekStart.formatted(date: .abbreviated, time: .omitted)) 那周：没有笔记")
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase3")
                } header: {
                    Text("记录三期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状时段规律").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomTimePattern.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        Text("日志字数周历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalLengthCalendar.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        ForEach(journalLengthCalendar.completeWeeks.reversed(), id: \.weekStart) { week in
                            Text(week.entryCount > 0
                                 ? "\(week.weekStart.formatted(date: .abbreviated, time: .omitted)) 那周：\(week.entryCount) 条、\(week.recordedDays) 天，共 \(week.totalCharacters) 字"
                                 : "\(week.weekStart.formatted(date: .abbreviated, time: .omitted)) 那周：没有日志")
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase4")
                } header: {
                    Text("记录四期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("用药季节趋势").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(medicationSeasonalTrend.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(medicationSeasonalTrend.seasons.reversed(), id: \.label) { season in
                            Text(season.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("标签年龄分布").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(tagAgeDistribution.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        ForEach(Array(tagAgeDistribution.rows.prefix(8)), id: \.tag) { row in
                            Text(row.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase5")
                } header: {
                    Text("记录五期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状季节趋势").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomSeasonalTrend.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomSeasonalTrend.seasons.reversed(), id: \.label) { season in
                            Text(season.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志年龄分布").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalAgeDistribution.detailLine)
                            .foregroundStyle(HealthTheme.muted)
                        ForEach(journalAgeDistribution.buckets, id: \.label) { bucket in
                            Text(bucket.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase6")
                } header: {
                    Text("记录六期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状周历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomWeeklyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomWeeklyCalendar.weeks.reversed(), id: \.weekStart) { week in
                            Text(week.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志周历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalWeeklyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalWeeklyCalendar.weeks.reversed(), id: \.weekStart) { week in
                            Text(week.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase7")
                } header: {
                    Text("记录七期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状月历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomMonthlyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomMonthlyCalendar.months.reversed(), id: \.monthStart) { month in
                            Text(month.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志月历").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalMonthlyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalMonthlyCalendar.months.reversed(), id: \.monthStart) { month in
                            Text(month.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase8")
                } header: {
                    Text("记录八期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状季度").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomQuarterlyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomQuarterlyCalendar.quarters.reversed(), id: \.quarterStart) { quarter in
                            Text(quarter.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志季度").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalQuarterlyCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalQuarterlyCalendar.quarters.reversed(), id: \.quarterStart) { quarter in
                            Text(quarter.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase9")
                } header: {
                    Text("记录九期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状年度").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomAnnualCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomAnnualCalendar.years.reversed(), id: \.yearStart) { year in
                            Text(year.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志年度").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalAnnualCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalAnnualCalendar.years.reversed(), id: \.yearStart) { year in
                            Text(year.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase10")
                } header: {
                    Text("记录十期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状时段").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomDaypartCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomDaypartCalendar.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志时段").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalDaypartCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalDaypartCalendar.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase11")
                } header: {
                    Text("记录十一期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状工作日周末").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomWeekdayWeekendCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomWeekdayWeekendCalendar.sides) { side in
                            Text(side.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志工作日周末").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalWeekdayWeekendCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalWeekdayWeekendCalendar.sides) { side in
                            Text(side.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase12")
                } header: {
                    Text("记录十二期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状星期几").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomWeekdayCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomWeekdayCalendar.days) { day in
                            Text(day.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志星期几").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalWeekdayCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalWeekdayCalendar.days) { day in
                            Text(day.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase13")
                } header: {
                    Text("记录十三期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状月份").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomMonthCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomMonthCalendar.months) { month in
                            Text(month.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志月份").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalMonthCalendar.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalMonthCalendar.months) { month in
                            Text(month.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase14")
                } header: {
                    Text("记录十四期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近30天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling30.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling30.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近30天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling30.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling30.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase15")
                } header: {
                    Text("记录十五期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近7天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling7.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling7.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近7天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling7.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling7.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase16")
                } header: {
                    Text("记录十六期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近14天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling14.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling14.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近14天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling14.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling14.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase17")
                } header: {
                    Text("记录十七期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近21天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling21.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling21.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近21天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling21.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling21.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase18")
                } header: {
                    Text("记录十八期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近28天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling28.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling28.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近28天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling28.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling28.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase19")
                } header: {
                    Text("记录十九期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近35天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling35.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling35.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近35天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling35.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling35.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase20")
                } header: {
                    Text("记录二十期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近42天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling42.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling42.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近42天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling42.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling42.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase21")
                } header: {
                    Text("记录二十一期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近49天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling49.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling49.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近49天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling49.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling49.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase22")
                } header: {
                    Text("记录二十二期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近56天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling56.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling56.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近56天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling56.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling56.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase23")
                } header: {
                    Text("记录二十三期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近63天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling63.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling63.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近63天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling63.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling63.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase24")
                } header: {
                    Text("记录二十四期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近70天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling70.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling70.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近70天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling70.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling70.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase25")
                } header: {
                    Text("记录二十五期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近77天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling77.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling77.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近77天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling77.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling77.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase26")
                } header: {
                    Text("记录二十六期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近84天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling84.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling84.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近84天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling84.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling84.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase27")
                } header: {
                    Text("记录二十七期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近91天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling91.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling91.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近91天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling91.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling91.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase28")
                } header: {
                    Text("记录二十八期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近98天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling98.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling98.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近98天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling98.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling98.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase29")
                } header: {
                    Text("记录二十九期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近105天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling105.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling105.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近105天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling105.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling105.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase30")
                } header: {
                    Text("记录三十期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近112天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling112.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling112.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近112天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling112.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling112.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase31")
                } header: {
                    Text("记录三十一期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近119天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling119.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling119.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近119天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling119.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling119.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase32")
                } header: {
                    Text("记录三十二期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近126天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling126.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling126.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近126天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling126.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling126.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase33")
                } header: {
                    Text("记录三十三期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近133天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling133.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling133.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近133天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling133.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling133.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase34")
                } header: {
                    Text("记录三十四期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近140天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling140.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling140.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近140天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling140.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling140.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase35")
                } header: {
                    Text("记录三十五期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近147天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling147.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling147.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近147天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling147.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling147.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase36")
                } header: {
                    Text("记录三十六期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近154天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling154.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling154.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近154天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling154.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling154.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase37")
                } header: {
                    Text("记录三十七期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近161天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling161.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling161.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近161天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling161.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling161.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase38")
                } header: {
                    Text("记录三十八期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    VStack(alignment: .leading, spacing: 19) {
                        Text("症状近168天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(symptomRolling168.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(symptomRolling168.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                        Text("日志近168天对照").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Text(journalRolling168.summaryLine)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4)
                            .foregroundStyle(.primary)
                        ForEach(journalRolling168.segments) { segment in
                            Text(segment.lineText)
                                .foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .font(.subheadline.weight(.medium)).tracking(-0.2)
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("records-deepening-phase39")
                } header: {
                    Text("记录三十九期")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                ForEach(MetricGroup.allCases) { group in
                    if !visibleMetrics(in: group).isEmpty {
                    Section(group.rawValue) {
                        ForEach(visibleMetrics(in: group)) { metric in
                            NavigationLink { MetricDetailView(metric: metric) } label: {
                                HStack {
                                    Image(systemName: metric.symbol)
                                        .frame(width: 42, height: 42)
                                        .background(groupTint(group).opacity(0.22),
                                                    in: RoundedRectangle(cornerRadius: 15))
                                        .overlay(RoundedRectangle(cornerRadius: 15)
                                            .stroke(groupTint(group).opacity(0.30), lineWidth: 1))
                                        .foregroundStyle(groupTint(group))
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(metric.name).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                                        Text(health.readings[metric.id].map {
                                                $0.recordedAt.formatted(date: .abbreviated, time: .omitted)
                                                    + (freshness(of: metric) == .stale ? " · 超过 7 天未更新" : "")
                                             } ?? "暂无可读取记录")
                                            .font(.caption.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                                    }
                                    Spacer()
                                    Text(health.readings[metric.id].map { "\(metric.display($0.value)) \(metric.unitText)" } ?? "—")
                                        .font(.system(.headline, design: .rounded, weight: .semibold).monospacedDigit()).tracking(-0.35)
                                }
                                .padding(.vertical, 9)
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel(health.readings[metric.id].map { "\(metric.name)，\(metric.display($0.value)) \(metric.unitText)" } ?? "\(metric.name)，暂无可读取记录")
                            }
                        }
                    }
                    }
                }
                if isFiltering && MetricGroup.allCases.allSatisfy({ visibleMetrics(in: $0).isEmpty }) {
                    Section {
                        HealthEmptyStateView(systemImage: "magnifyingglass",
                            title: searchText.isEmpty ? "当前筛选下没有指标" : "没有找到「\(searchText)」",
                            message: "换个关键词或清除筛选试试，例如心率、HRV、血氧饱和度；没有记录不等于测量正常。")
                    }
                }
                Section {
                    if journal.entries.isEmpty {
                        HealthEmptyStateView(systemImage: "square.and.pencil",
                            title: "暂无笔记",
                            message: "点上方「添加症状、用药或健康笔记」记第一条。")
                    } else if visibleJournal.isEmpty {
                        HealthEmptyStateView(systemImage: "magnifyingglass",
                            title: "当前筛选下没有日志",
                            message: "换个关键词或清除筛选；日志本身没有被删除。")
                    }
                    ForEach(visibleJournal) { entry in
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text(entry.category.rawValue)
                                    .font(.caption.weight(.semibold)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.teal)
                                    .padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(HealthTheme.teal.opacity(0.22), in: Capsule())
                                    .overlay(Capsule().stroke(HealthTheme.teal.opacity(0.30), lineWidth: 1))
                                Spacer()
                                Text(entry.timestamp, style: .date)
                                    .font(.caption.weight(.medium).monospacedDigit()).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(entry.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                            if !entry.detail.isEmpty { Text(entry.detail).font(.subheadline).tracking(-0.2).lineSpacing(7) }
                        }.padding(.vertical, 12)
                        .swipeActions {
                            Button("删除", role: .destructive) { journal.remove(id: entry.id) }
                        }
                    }
                } header: {
                    Text("个人健康日志")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(30)
            .lineSpacing(7)
            .monospacedDigit()
            .listRowSeparatorTint(HealthTheme.muted.opacity(0.06))
            .tint(HealthTheme.teal)
            .scrollContentBackground(.hidden)
            .background(HealthTheme.canvas.ignoresSafeArea())
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .navigationTitle("健康数据库")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "搜索指标或日志，如血氧饱和度、用药")
            .sheet(isPresented: $showingMeasurement) { ManualMeasurementView() }
            .sheet(isPresented: $showingJournal) { JournalEntryView() }
            .alert("本地记录", isPresented: Binding(
                get: { journal.errorMessage != nil },
                set: { if !$0 { journal.errorMessage = nil } }
            )) { Button("好的", role: .cancel) { journal.errorMessage = nil } }
            message: { Text(journal.errorMessage ?? "") }
        }
    }
}

struct ManualMeasurementView: View {
    @EnvironmentObject private var health: HealthViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind = 0
    @State private var value1 = ""
    @State private var value2 = ""
    @State private var busy = false
    @State private var localError: String?
    private let labels = ["血压（mmHg）", "血糖（mg/dL）", "体重（kg）"]

    var body: some View {
        NavigationStack {
            Form {
                Picker("测量类型", selection: $kind) {
                    ForEach(labels.indices, id: \.self) { index in Text(labels[index]).tag(index) }
                }
                .pickerStyle(.segmented)
                TextField(kind == 0 ? "收缩压，例如 120" : (kind == 1 ? "血糖 mg/dL" : "体重 kg"), text: $value1)
                    .keyboardType(.decimalPad)
                if kind == 0 {
                    TextField("舒张压，例如 80", text: $value2).keyboardType(.decimalPad)
                }
                Text("仅写入你明确录入的测量数据；请按照真实测量结果填写，不要填估计值。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
            .listSectionSpacing(30)
            .tint(HealthTheme.teal)
            .navigationTitle("录入健康测量")
            .alert("保存失败", isPresented: Binding(
                get: { localError != nil },
                set: { if !$0 { localError = nil } }
            )) { Button("好的", role: .cancel) { localError = nil } }
            message: { Text(localError ?? "") }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        guard let one = Double(value1) else { return }
                        busy = true
                        Task {
                            let saved: Bool
                            switch kind {
                            case 0:
                                saved = await health.savePressure(systolic: one, diastolic: Double(value2) ?? 0)
                            case 1: saved = await health.saveGlucose(one)
                            default: saved = await health.saveWeight(one)
                            }
                            busy = false
                            if saved { dismiss() }
                            else { localError = health.message ?? "写入失败，请检查 Apple 健康权限" }
                        }
                    }
                    .disabled(busy || Double(value1) == nil || (kind == 0 && Double(value2) == nil))
                }
            }
        }
    }
}

struct JournalEntryView: View {
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @State private var category: JournalEntry.Category = .symptom
    @State private var title = ""
    @State private var detail = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("类别", selection: $category) {
                    ForEach(JournalEntry.Category.allCases, id: \.self) { value in
                        Text(value.rawValue).tag(value)
                    }
                }
                TextField("标题，例如：服药后轻微不适", text: $title)
                TextField("记录详情", text: $detail, axis: .vertical)
                    .lineLimit(3...8)
                Text("该笔记只保存在本机应用私有目录中，并已纳入「身体报告历史 → 本地备份」的导出与恢复。卸载 App 可能删除数据，请先导出备份。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted).lineSpacing(7)
            }
            .listSectionSpacing(30)
            .tint(HealthTheme.teal)
            .navigationTitle("新增健康记录")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { journal.add(category: category, title: title, detail: detail); dismiss() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
