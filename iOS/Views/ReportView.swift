import SwiftUI
import HealthCore

struct ReportView: View {
    @EnvironmentObject private var health: HealthViewModel
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var exportState: PrimaryButtonState = .idle
    @State private var period = ReportPeriod.week
    @State private var periodReport: PeriodHealthReport?
    @State private var retry = 0
    @State private var pulseSessions: [WeeklyHealthSummary.PulseSession] = []
    @State private var exportInfo: String?
    /// Build 78/84：报告趋势自有长窗趋势（731 天，覆盖季度与年度同期），不覆盖其他页共用的 30 天 trends。
    @State private var monthlyTrends: [String: [TrendPoint]] = [:]
    @State private var monthlyTrendFailed = false
    /// Build 89：导出历史只存本机（时间/时段/大小，不含健康数值）。
    @AppStorage("reportExportHistory") private var exportHistoryJSON = ""

    private struct LoadKey: Equatable {
        let period: ReportPeriod
        let refreshed: Date?
        let retry: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    HealthHero {
                        VStack(alignment: .leading, spacing: 22) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(.title, design: .rounded, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 76, height: 76)
                                .background(Circle().fill(.white.opacity(0.28)))
                                .overlay(Circle().stroke(.white.opacity(0.44), lineWidth: 1))
                                .accessibilityHidden(true)
                            Label("PRIVATE HEALTH REPORT", systemImage: "lock.shield.fill")
                                .font(.caption2.weight(.bold)).tracking(1.7).foregroundStyle(.white.opacity(0.85))
                                .padding(.horizontal, 16).padding(.vertical, 11)
                                .background(Capsule().fill(.white.opacity(0.26)))
                                .overlay(Capsule().stroke(.white.opacity(0.38), lineWidth: 1))
                            Text("把每一次记录，变成更清晰的理解")
                                .font(.system(.title, design: .rounded, weight: .bold)).tracking(-0.8).foregroundStyle(.white)
                                .lineSpacing(8)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("本机生成 · 不上传云端 · 数据可溯源")
                                .font(.subheadline.weight(.semibold)).tracking(-0.25).foregroundStyle(.white.opacity(0.92))
                        }
                    }
                    SectionHeadline(title: "时段报告", subtitle: "本机 Apple 健康 · 统计至本次读取时刻")
                    Picker("报告时段", selection: $period) {
                        Text("今日").tag(ReportPeriod.day)
                        Text("近 7 天").tag(ReportPeriod.week)
                        Text("近 30 天").tag(ReportPeriod.month)
                    }.pickerStyle(.segmented)
                    .tint(HealthTheme.teal)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color.primary.opacity(0.11)))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.primary.opacity(0.18), lineWidth: 1))
                    .accessibilityHint("选择今日、近 7 天或近 30 天报告")
                    if let report = periodReport, report.period == period {
                        Text(report.rangeText).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.55).foregroundStyle(HealthTheme.ink)
                        HealthCard {
                            VStack(alignment: .leading, spacing: 20) {
                                ForEach(Array(report.rows.enumerated()), id: \.offset) { index, row in
                                    if index > 0 { Divider().opacity(0.22) }
                                    CompactMetricRow(title: row.name, detail: row.detail,
                                                     value: row.result, tint: HealthTheme.ink)
                                }
                            }
                        }
                        Text("缺失日期不计入汇总。今天仅统计至读取时刻。")
                            .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        Button("重新读取时段数据") { retry += 1 }
                            .buttonStyle(.bordered).controlSize(.large)
                    } else {
                        ProgressView("正在读取时段数据")
                            .frame(maxWidth: .infinity, minHeight: 172)
                    }
                    SectionHeadline(title: "周报小结", subtitle: "近7天 · 与今日页同口径，只整理实测")
                    summaryCard(weeklySummary, shareTitle: "分享周报小结",
                                identifier: "report-weekly-summary",
                                shareIdentifier: "report-weekly-share")
                    SectionHeadline(title: "月报小结", subtitle: "近30天 · 与周报同口径，只整理实测")
                    summaryCard(monthlySummary, shareTitle: "分享月报小结",
                                identifier: "report-monthly-summary",
                                shareIdentifier: "report-monthly-share")
                    SectionHeadline(title: "月报趋势对比", subtitle: "近30个完整日 vs 前30个完整日 · 只提示变化")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(monthlyComparisons) { comparison in
                                VStack(alignment: .leading, spacing: 9) {
                                    Text(comparison.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                    Text(comparison.detailLine).font(.subheadline.weight(.medium)).tracking(-0.25)
                                        .foregroundStyle(HealthTheme.muted)
                                }
                            }
                            Text(monthlyTrendFailed
                                 ? "长窗趋势读取失败，上面按已有记录整理；读取失败不等于没有记录。"
                                 : ReportDeepening.monthlyTrendNote)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-monthly-trend")
                    SectionHeadline(title: "季度趋势", subtitle: "近90个完整日 vs 前90个完整日 · 只提示变化")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(quarterlyComparisons) { comparison in
                                VStack(alignment: .leading, spacing: 9) {
                                    Text(comparison.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                    Text(comparison.detailLine).font(.subheadline.weight(.medium)).tracking(-0.25)
                                        .foregroundStyle(HealthTheme.muted)
                                }
                            }
                            Text(monthlyTrendFailed
                                 ? "长窗趋势读取失败，上面按已有记录整理；读取失败不等于没有记录。"
                                 : ReportDeepeningPhase2.quarterlyTrendNote)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-quarterly-trend")
                    SectionHeadline(title: "年度回顾", subtitle: "本年至今 vs 去年同期 · 骨架整理，只提示变化")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(annualReview.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(annualReview.sections) { section in
                                VStack(alignment: .leading, spacing: 9) {
                                    Text(section.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                    Text(section.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                        .foregroundStyle(HealthTheme.muted)
                                }
                            }
                            Text("主睡眠按近 186 天月历窗整理，覆盖不到的时段只标部分、不当没有记录。\n"
                                 + annualReview.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-annual-review")
                    SectionHeadline(title: "月报归档清单", subtitle: "最近 6 个完整月逐月核对覆盖 · 本月单列")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveChecklist.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            VStack(alignment: .leading, spacing: 9) {
                                Text(archiveChecklist.currentMonth.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                Text(archiveChecklist.currentMonth.detailLine)
                                    .font(.subheadline.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                            }
                            ForEach(archiveChecklist.months) { month in
                                VStack(alignment: .leading, spacing: 9) {
                                    Text("\(month.title)：\(month.status.label)").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                    Text(month.detailLine).font(.subheadline.weight(.medium)).tracking(-0.25)
                                        .foregroundStyle(HealthTheme.muted)
                                }
                            }
                            Text("主睡眠按近 186 天月历窗整理，覆盖不到的月份睡眠天数会偏少，只标部分、不当没有记录。\n"
                                 + archiveChecklist.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-checklist")
                    SectionHeadline(title: "年度归档清单", subtitle: "本年完整月与去年全年逐月核对 · 本月单列")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(yearlyArchive.years) { year in
                                VStack(alignment: .leading, spacing: 9) {
                                    Text(year.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                                    Text(year.summaryLine).font(.subheadline.weight(.medium)).tracking(-0.25)
                                        .foregroundStyle(HealthTheme.muted)
                                }
                            }
                            Text(yearlyArchive.currentMonth.line)
                                .font(.subheadline.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                            Text(yearlyArchive.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-yearly-archive")
                    SectionHeadline(title: "导出完整度趋势", subtitle: "最近 6 个完整月覆盖完整度与本机导出次数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(exportCompleteness.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(exportCompleteness.months) { month in
                                Text(month.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(exportCompleteness.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-export-completeness-trend")
                    SectionHeadline(title: "完整度季节趋势", subtitle: "最近五个自然季覆盖完整度 · 本季算到昨日")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessSeasonal.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessSeasonal.seasons.reversed()) { season in
                                Text(season.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessSeasonal.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-seasonal")
                    SectionHeadline(title: "归档年龄分布", subtitle: "最近 24 个完整月按结束年龄分档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveAge.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveAge.bands) { band in
                                Text(band.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveAge.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-age-distribution")
                    SectionHeadline(title: "完整度年龄分布", subtitle: "近 186 个完整日按年龄分档覆盖完整度 · 今天不计")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessAge.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessAge.bands) { band in
                                Text(band.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessAge.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-age-distribution")
                    SectionHeadline(title: "归档季节趋势", subtitle: "最近五个完整自然季可归档构成 · 本季不进趋势")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveSeasonal.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveSeasonal.seasons.reversed()) { season in
                                Text(season.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveSeasonal.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-seasonal-trend")
                    SectionHeadline(title: "完整度周历", subtitle: "8 个完整自然周 + 本周至今覆盖完整度 · 今天不计")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessWeekly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessWeekly.weeks.reversed()) { week in
                                Text(week.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessWeekly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-weekly-calendar")
                    SectionHeadline(title: "归档周历", subtitle: "8 个完整自然周 + 本周至今逐周核对覆盖")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveWeekly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveWeekly.weeks.reversed()) { week in
                                Text(week.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveWeekly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-weekly-calendar")
                    SectionHeadline(title: "完整度月历", subtitle: "6 个完整自然月 + 本月至今覆盖完整度 · 今天不计")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessMonthly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessMonthly.months.reversed()) { month in
                                Text(month.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，最早完整月的睡眠天数可能被低估，只标覆盖、不当没有记录。\n"
                                 + completenessMonthly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-monthly-calendar")
                    SectionHeadline(title: "归档月历", subtitle: "6 个完整自然月 + 本月至今逐月核对覆盖")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveMonthly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveMonthly.months.reversed()) { month in
                                Text(month.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，最早完整月的睡眠天数可能被低估，只标部分、不当没有记录。\n"
                                 + archiveMonthly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-monthly-calendar")
                    SectionHeadline(title: "完整度季度", subtitle: "3 个完整自然季度 + 本季至今覆盖完整度 · 今天不计")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessQuarterly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessQuarterly.quarters.reversed()) { quarter in
                                Text(quarter.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，更早季度的睡眠天数可能被低估，只标覆盖、不当没有记录。\n"
                                 + completenessQuarterly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-quarterly-calendar")
                    SectionHeadline(title: "归档季度", subtitle: "3 个完整自然季度 + 本季至今逐季核对覆盖")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveQuarterly.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveQuarterly.quarters.reversed()) { quarter in
                                Text(quarter.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，更早季度的睡眠天数可能被低估，只标部分、不当没有记录。\n"
                                 + archiveQuarterly.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-quarterly-calendar")
                    SectionHeadline(title: "完整度年度", subtitle: "上一个完整自然年 + 本年至今覆盖完整度 · 今天不计")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessAnnual.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessAnnual.years.reversed()) { year in
                                Text(year.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，上一年的睡眠天数可能被低估，只标覆盖、不当没有记录。\n"
                                 + completenessAnnual.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-annual-calendar")
                    SectionHeadline(title: "归档年度", subtitle: "上一个完整自然年 + 本年至今逐年核对覆盖")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveAnnual.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveAnnual.years.reversed()) { year in
                                Text(year.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text("主睡眠按近 186 天月历窗整理，上一年的睡眠天数可能被低估，只标部分、不当没有记录。\n"
                                 + archiveAnnual.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-annual-calendar")
                    SectionHeadline(title: "完整度时段", subtitle: "近 90 个完整日记录落在晨/午/晚/夜 · 日汇总点无时段信息")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessDaypart.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessDaypart.dayparts, id: \.daypart) { part in
                                Text(part.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessDaypart.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-daypart-calendar")
                    SectionHeadline(title: "归档时段", subtitle: "近 90 个完整日逐时段核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveDaypart.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveDaypart.dayparts, id: \.daypart) { part in
                                Text(part.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveDaypart.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-daypart-calendar")
                    SectionHeadline(title: "完整度工作日周末", subtitle: "近 90 个完整日工作日与周末完整度 · 只按星期几分")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessWeekdayWeekend.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessWeekdayWeekend.sides, id: \.kind) { side in
                                Text(side.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessWeekdayWeekend.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-weekday-weekend-calendar")
                    SectionHeadline(title: "归档工作日周末", subtitle: "近 90 个完整日逐边核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveWeekdayWeekend.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveWeekdayWeekend.sides, id: \.kind) { side in
                                Text(side.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveWeekdayWeekend.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-weekday-weekend-calendar")
                    SectionHeadline(title: "完整度星期几", subtitle: "近 90 个完整日逐星期完整度 · 只按星期几分")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessWeekday.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessWeekday.days, id: \.weekday) { day in
                                Text(day.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessWeekday.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-weekday-calendar")
                    SectionHeadline(title: "归档星期几", subtitle: "近 90 个完整日逐星期核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveWeekday.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveWeekday.days, id: \.weekday) { day in
                                Text(day.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveWeekday.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-weekday-calendar")
                    SectionHeadline(title: "完整度月份", subtitle: "近 365 个完整日逐月完整度 · 不同年份同月合并")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessMonth.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessMonth.months, id: \.month) { month in
                                Text(month.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessMonth.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-month-calendar")
                    SectionHeadline(title: "归档月份", subtitle: "近 365 个完整日逐月核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveMonth.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveMonth.months, id: \.month) { month in
                                Text(month.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveMonth.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-month-calendar")
                    SectionHeadline(title: "完整度近30天对照", subtitle: "近 30 个完整日与此前 30 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRecent.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRecent.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRecent.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling30")
                    SectionHeadline(title: "归档近30天对照", subtitle: "近 30 个完整日与此前 30 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRecent.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRecent.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRecent.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling30")
                    SectionHeadline(title: "完整度近7天对照", subtitle: "近 7 个完整日与此前 7 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling7.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling7.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling7.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling7")
                    SectionHeadline(title: "归档近7天对照", subtitle: "近 7 个完整日与此前 7 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling7.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling7.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling7.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling7")
                    SectionHeadline(title: "完整度近14天对照", subtitle: "近 14 个完整日与此前 14 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling14.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling14.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling14.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling14")
                    SectionHeadline(title: "归档近14天对照", subtitle: "近 14 个完整日与此前 14 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling14.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling14.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling14.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling14")
                    SectionHeadline(title: "完整度近21天对照", subtitle: "近 21 个完整日与此前 21 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling21.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling21.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling21.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling21")
                    SectionHeadline(title: "归档近21天对照", subtitle: "近 21 个完整日与此前 21 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling21.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling21.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling21.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling21")
                    SectionHeadline(title: "完整度近28天对照", subtitle: "近 28 个完整日与此前 28 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling28.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling28.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling28.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling28")
                    SectionHeadline(title: "归档近28天对照", subtitle: "近 28 个完整日与此前 28 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling28.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling28.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling28.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling28")
                    SectionHeadline(title: "完整度近35天对照", subtitle: "近 35 个完整日与此前 35 个完整日 · 今天不进窗口")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling35.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling35.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling35.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling35")
                    SectionHeadline(title: "归档近35天对照", subtitle: "近 35 个完整日与此前 35 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling35.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling35.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling35.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling35")
                    SectionHeadline(title: "完整度近42天对照", subtitle: "近 42 个完整日与此前 42 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling42.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling42.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling42.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling42")
                    SectionHeadline(title: "归档近42天对照", subtitle: "近 42 个完整日与此前 42 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling42.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling42.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling42.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling42")
                    SectionHeadline(title: "完整度近49天对照", subtitle: "近 49 个完整日与此前 49 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling49.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling49.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling49.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling49")
                    SectionHeadline(title: "归档近49天对照", subtitle: "近 49 个完整日与此前 49 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling49.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling49.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling49.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling49")
                    SectionHeadline(title: "完整度近56天对照", subtitle: "近 56 个完整日与此前 56 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling56.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling56.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling56.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling56")
                    SectionHeadline(title: "归档近56天对照", subtitle: "近 56 个完整日与此前 56 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling56.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling56.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling56.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling56")
                    SectionHeadline(title: "完整度近63天对照", subtitle: "近 63 个完整日与此前 63 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling63.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling63.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling63.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling63")
                    SectionHeadline(title: "归档近63天对照", subtitle: "近 63 个完整日与此前 63 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling63.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling63.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling63.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling63")
                    SectionHeadline(title: "完整度近70天对照", subtitle: "近 70 个完整日与此前 70 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling70.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling70.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling70.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling70")
                    SectionHeadline(title: "归档近70天对照", subtitle: "近 70 个完整日与此前 70 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling70.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling70.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling70.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling70")
                    SectionHeadline(title: "完整度近77天对照", subtitle: "近 77 个完整日与此前 77 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling77.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling77.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling77.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling77")
                    SectionHeadline(title: "归档近77天对照", subtitle: "近 77 个完整日与此前 77 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling77.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling77.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling77.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling77")
                    SectionHeadline(title: "完整度近84天对照", subtitle: "近 84 个完整日与此前 84 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling84.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling84.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling84.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling84")
                    SectionHeadline(title: "归档近84天对照", subtitle: "近 84 个完整日与此前 84 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling84.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling84.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling84.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling84")
                    SectionHeadline(title: "完整度近91天对照", subtitle: "近 91 个完整日与此前 91 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling91.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling91.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling91.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling91")
                    SectionHeadline(title: "归档近91天对照", subtitle: "近 91 个完整日与此前 91 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling91.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling91.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling91.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling91")
                    SectionHeadline(title: "完整度近98天对照", subtitle: "近 98 个完整日与此前 98 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling98.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling98.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling98.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling98")
                    SectionHeadline(title: "归档近98天对照", subtitle: "近 98 个完整日与此前 98 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling98.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling98.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling98.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling98")
                    SectionHeadline(title: "完整度近105天对照", subtitle: "近 105 个完整日与此前 105 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling105.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling105.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling105.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling105")
                    SectionHeadline(title: "归档近105天对照", subtitle: "近 105 个完整日与此前 105 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling105.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling105.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling105.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling105")
                    SectionHeadline(title: "完整度近112天对照", subtitle: "近 112 个完整日与此前 112 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling112.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling112.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling112.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling112")
                    SectionHeadline(title: "归档近112天对照", subtitle: "近 112 个完整日与此前 112 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling112.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling112.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling112.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling112")
                    SectionHeadline(title: "完整度近119天对照", subtitle: "近 119 个完整日与此前 119 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling119.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling119.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling119.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling119")
                    SectionHeadline(title: "归档近119天对照", subtitle: "近 119 个完整日与此前 119 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling119.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling119.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling119.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling119")
                    SectionHeadline(title: "完整度近126天对照", subtitle: "近 126 个完整日与此前 126 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling126.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling126.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling126.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling126")
                    SectionHeadline(title: "归档近126天对照", subtitle: "近 126 个完整日与此前 126 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling126.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling126.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling126.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling126")
                    SectionHeadline(title: "完整度近133天对照", subtitle: "近 133 个完整日与此前 133 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling133.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling133.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling133.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling133")
                    SectionHeadline(title: "归档近133天对照", subtitle: "近 133 个完整日与此前 133 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling133.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling133.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling133.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling133")
                    SectionHeadline(title: "完整度近140天对照", subtitle: "近 140 个完整日与此前 140 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling140.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling140.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling140.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling140")
                    SectionHeadline(title: "归档近140天对照", subtitle: "近 140 个完整日与此前 140 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling140.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling140.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling140.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling140")
                    SectionHeadline(title: "完整度近147天对照", subtitle: "近 147 个完整日与此前 147 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling147.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling147.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling147.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling147")
                    SectionHeadline(title: "归档近147天对照", subtitle: "近 147 个完整日与此前 147 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling147.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling147.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling147.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling147")
                    SectionHeadline(title: "完整度近154天对照", subtitle: "近 154 个完整日与此前 154 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling154.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling154.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling154.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling154")
                    SectionHeadline(title: "归档近154天对照", subtitle: "近 154 个完整日与此前 154 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling154.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling154.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling154.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling154")
                    SectionHeadline(title: "完整度近161天对照", subtitle: "近 161 个完整日与此前 161 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling161.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling161.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling161.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling161")
                    SectionHeadline(title: "归档近161天对照", subtitle: "近 161 个完整日与此前 161 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling161.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling161.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling161.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling161")
                    SectionHeadline(title: "完整度近168天对照", subtitle: "近 168 个完整日与此前 168 个完整日类·天完整度 · 不是健康分数")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(completenessRolling168.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessRolling168.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(completenessRolling168.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-rolling168")
                    SectionHeadline(title: "归档近168天对照", subtitle: "近 168 个完整日与此前 168 个完整日核对构成 · 不判可归档")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(archiveRolling168.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(archiveRolling168.segments, id: \.label) { segment in
                                Text(segment.line).font(.subheadline.weight(.medium)).tracking(-0.25)
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(archiveRolling168.note)
                                .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-archive-rolling168")
                    SectionHeadline(title: "最近记录观察", subtitle: "以下观察依据最近一次刷新，可包含所选时段之前的记录")
                    if health.insights.isEmpty {
                        HealthCard {
                            Text("暂无观察。戴表记录几天、把脉测几次后，这里会给出变化提示。")
                                .font(.subheadline.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    ForEach(health.insights) { insight in
                        HealthCard {
                            VStack(alignment: .leading, spacing: 20) {
                                HStack(spacing: 16) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(HealthTheme.teal)
                                        .frame(width: 42, height: 42)
                                        .background(Circle().fill(HealthTheme.teal.opacity(0.22)))
                                        .overlay(Circle().stroke(HealthTheme.teal.opacity(0.28), lineWidth: 1))
                                        .accessibilityHidden(true)
                                    Text(insight.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4).foregroundStyle(HealthTheme.ink)
                                }
                                Text(insight.body).font(.subheadline.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                            }
                        }
                    }
                    if let refreshed = health.lastRefreshedAt {
                        Text("读取时间：\(ChineseDateTime.full(refreshed))")
                            .font(.caption).tracking(-0.12).foregroundStyle(HealthTheme.muted).monospacedDigit()
                    }
                    SectionHeadline(title: "报告完整度清单", subtitle: "生成 PDF 前先核对纳入与缺失")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 18) {
                            Text(ReportDeepening.completenessSummary(completenessItems))
                                .font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(completenessItems) { item in
                                Text(item.line)
                            }
                            Divider().opacity(0.22)
                            Text("周报、月报与月报趋势对比均纳入页面整理；PDF 纳入时段报告、周报与月报小结，缺失逐项列明。")
                                .foregroundStyle(HealthTheme.muted)
                        }
                        .font(.subheadline).tracking(-0.25)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-completeness-checklist")
                    SectionHeadline(title: "导出前检查", subtitle: "阻塞项解决后才能生成 PDF，提醒项不阻塞")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(preExportCheck.lines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                            }
                        }
                        .font(.subheadline).tracking(-0.25)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-export-completeness")
                    HealthPrimaryButton(
                        title: exportState == .success ? "已生成 PDF" : "生成本地 PDF 健康摘要",
                        icon: "square.and.arrow.up",
                        state: exportState
                    ) {
                        do {
                            guard let report = periodReport, report.period == period else { return }
                            let url = try PDFReportExporter.export(periodReport: report, readings: health.readings,
                                                                     sleep: health.sleep,
                                                                     insights: health.insights,
                                                                     failedMetricIDs: health.failedMetricIDs,
                                                                     weeklyLines: weeklySummary.textLines,
                                                                     monthlyLines: monthlySummary.textLines)
                            exportURL = url
                            let bytes = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? nil
                            exportInfo = "已生成 \(url.lastPathComponent)"
                                + (bytes.map { " · \(max(1, $0 / 1024)) KB" } ?? "")
                                + " · \(ChineseDateTime.full(Date()))"
                            exportState = .success
                            exportHistoryJSON = ReportDeepeningPhase3.encodeExportRecords(
                                ReportDeepeningPhase3.appendingExportRecord(
                                    .init(date: Date(), periodLabel: periodLabel,
                                          fileName: url.lastPathComponent,
                                          byteCount: bytes),
                                    to: exportHistoryRecords))
                        } catch {
                            exportError = error.localizedDescription
                            exportState = .failure
                        }
                    }
                    .disabled(!preExportCheck.canExport)
                    if let exportInfo {
                        Text(exportInfo).font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                            .accessibilityIdentifier("report-export-info")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("分享本次 PDF 报告", systemImage: "doc.richtext")
                                .font(.system(.headline, design: .rounded, weight: .semibold)).tracking(-0.3)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }.buttonStyle(.bordered).controlSize(.large)
                    }
                    SectionHeadline(title: "导出历史", subtitle: "只记时间、时段与大小 · 只存本机")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 18) {
                            Text(exportHistory.summaryLine).font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.45)
                            ForEach(Array(exportHistory.lines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                            }
                            if !exportHistoryJSON.isEmpty && exportHistoryRecords.isEmpty {
                                Text("导出记录读不出来，已按暂无记录整理；读不出来不等于没导出过。")
                                    .foregroundStyle(HealthTheme.muted)
                            }
                            Text(exportHistory.note)
                                .foregroundStyle(HealthTheme.muted)
                            if !exportHistoryRecords.isEmpty {
                                Button("清空导出历史", role: .destructive) {
                                    exportHistoryJSON = ""
                                }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("report-export-history-clear")
                            }
                        }
                        .font(.subheadline).tracking(-0.25)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityIdentifier("report-export-history")
                    HealthCard {
                        VStack(alignment: .leading, spacing: 20) {
                            Label("分析可信度说明", systemImage: "info.circle.fill")
                                .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4).foregroundStyle(HealthTheme.ink)
                            Text("当前版本为离线规则解读，不调用远程 AI。没有数据时不输出健康分数或疾病风险结论。后续 AI 接入必须独立授权并提供完整数据处理说明。")
                                .font(.subheadline.weight(.medium)).tracking(-0.25).foregroundStyle(HealthTheme.muted)
                        }
                    }
                }
                .lineSpacing(7)
                .monospacedDigit()
                .padding(.horizontal, 26)
                .padding(.top, 30)
                .padding(.bottom, 52)
            }
            .task(id: LoadKey(period: period, refreshed: health.lastRefreshedAt, retry: retry)) {
                periodReport = nil
                exportURL = nil
                exportInfo = nil
                exportState = .idle
                do {
                    let report = try await PeriodHealthReport.read(period: period, repository: HealthKitRepository())
                    try Task.checkCancellation()
                    periodReport = report
                } catch { /* A new selection or navigation cancels the old report. */ }
            }
            .task(id: health.lastRefreshedAt) { await loadMonthlyTrendData() }
            .onAppear { loadPulseSessions() }
            .background(HealthTheme.canvas.ignoresSafeArea())
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .navigationTitle("健康报告")
            .alert("导出失败", isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )) { Button("好的", role: .cancel) { exportError = nil } }
            message: { Text(exportError ?? "") }
        }
    }

    @ViewBuilder
    private func summaryCard(_ summary: WeeklyHealthSummary.Result, shareTitle: String,
                             identifier: String, shareIdentifier: String) -> some View {
        HealthCard {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(summary.items) { item in
                    VStack(alignment: .leading, spacing: 9) {
                        Text(item.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.4)
                        Text(item.detail).font(.subheadline.weight(.medium)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.muted)
                    }
                }
                if !summary.missingItems.isEmpty {
                    Text("数据不足未纳入：" + summary.missingItems.joined(separator: "、")
                        + "。缺失不等于正常。")
                        .font(.footnote).tracking(-0.12).foregroundStyle(HealthTheme.muted).lineSpacing(7)
                }
                ShareLink(item: summary.shareText(
                    sourceNote: "本机 Apple 健康（睡眠、步数、静息心率、HRV SDNN）与本机把脉档案，统计至本次读取时刻")) {
                    Label(shareTitle, systemImage: "square.and.arrow.up")
                        .font(.system(.headline, design: .rounded, weight: .semibold)).tracking(-0.3)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier(shareIdentifier)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Build 78 报告深化

    private var monthlyComparisons: [ReportDeepening.TrendComparison] {
        ReportDeepening.monthlyComparisons(monthlyTrendInputs, now: Date())
    }

    /// 睡眠优先用 186 天月历窗（覆盖 60 天对比），趋势优先用自有长窗，
    /// 未加载到时退回共用 trends，口径仍由 Core 按完整日切窗。
    private var monthlyTrendInputs: WeeklyHealthSummary.Inputs {
        let sleepDays = health.sleepCalendarHistory.isEmpty
            ? health.sleepHistory : health.sleepCalendarHistory
        func points(_ id: String) -> [WeeklyHealthSummary.DayValue] {
            (monthlyTrends[id] ?? health.trends[id] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) }
        }
        return .init(
            sleepHours: sleepDays
                .filter { $0.hasRecord && !$0.isAnomalous }
                .map { .init(date: $0.date, value: Double($0.asleepMinutes) / 60) },
            steps: points("stepCount"),
            restingHeartRate: points("restingHeartRate"),
            hrvSDNN: points("hrv"),
            pulseSessions: pulseSessions)
    }

    // MARK: - Build 84 报告二期

    private var quarterlyComparisons: [ReportDeepeningPhase2.QuarterlyComparison] {
        ReportDeepeningPhase2.quarterlyComparisons(monthlyTrendInputs, now: Date())
    }

    private var annualReview: ReportDeepeningPhase2.AnnualReview {
        ReportDeepeningPhase2.annualReview(monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 89 报告三期

    private var archiveChecklist: ReportDeepeningPhase3.ArchiveChecklist {
        ReportDeepeningPhase3.monthlyArchiveChecklist(monthlyTrendInputs, now: Date())
    }

    private var exportHistoryRecords: [ReportDeepeningPhase3.ExportRecord] {
        ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON)
    }

    private var exportHistory: ReportDeepeningPhase3.ExportHistory {
        ReportDeepeningPhase3.exportHistory(exportHistoryRecords, now: Date())
    }

    // MARK: - Build 94 报告四期

    private var yearlyArchive: ReportDeepeningPhase4.YearlyArchiveChecklist {
        ReportDeepeningPhase4.yearlyArchiveChecklist(monthlyTrendInputs, now: Date())
    }

    private var exportCompleteness: ReportDeepeningPhase4.ExportCompletenessTrend {
        ReportDeepeningPhase4.exportCompletenessTrend(
            monthlyTrendInputs, exportRecords: exportHistoryRecords, now: Date())
    }

    // MARK: - Build 99 报告五期

    private var completenessSeasonal: ReportDeepeningPhase5.CompletenessSeasonalTrend {
        ReportDeepeningPhase5.completenessSeasonalTrend(
            monthlyTrendInputs, now: Date())
    }

    private var archiveAge: ReportDeepeningPhase5.ArchiveAgeDistribution {
        ReportDeepeningPhase5.archiveAgeDistribution(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 104 报告六期

    private var completenessAge: ReportDeepeningPhase6.CompletenessAgeDistribution {
        ReportDeepeningPhase6.completenessAgeDistribution(
            monthlyTrendInputs, now: Date())
    }

    private var archiveSeasonal: ReportDeepeningPhase6.ArchiveSeasonalTrend {
        ReportDeepeningPhase6.archiveSeasonalTrend(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 109 报告七期

    private var completenessWeekly: ReportDeepeningPhase7.CompletenessWeeklyCalendar {
        ReportDeepeningPhase7.completenessWeeklyCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveWeekly: ReportDeepeningPhase7.ArchiveWeeklyCalendar {
        ReportDeepeningPhase7.archiveWeeklyCalendar(
            monthlyTrendInputs, now: Date())
    }


    // MARK: - Build 114 报告八期

    private var completenessMonthly: ReportDeepeningPhase8.CompletenessMonthlyCalendar {
        ReportDeepeningPhase8.completenessMonthlyCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveMonthly: ReportDeepeningPhase8.ArchiveMonthlyCalendar {
        ReportDeepeningPhase8.archiveMonthlyCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 119 报告九期

    private var completenessQuarterly: ReportDeepeningPhase9.CompletenessQuarterlyCalendar {
        ReportDeepeningPhase9.completenessQuarterlyCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveQuarterly: ReportDeepeningPhase9.ArchiveQuarterlyCalendar {
        ReportDeepeningPhase9.archiveQuarterlyCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 124 报告十期

    private var completenessAnnual: ReportDeepeningPhase10.CompletenessAnnualCalendar {
        ReportDeepeningPhase10.completenessAnnualCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveAnnual: ReportDeepeningPhase10.ArchiveAnnualCalendar {
        ReportDeepeningPhase10.archiveAnnualCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 129 报告十一期

    private var completenessDaypart: ReportDeepeningPhase11.CompletenessDaypartCalendar {
        ReportDeepeningPhase11.completenessDaypartCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveDaypart: ReportDeepeningPhase11.ArchiveDaypartCalendar {
        ReportDeepeningPhase11.archiveDaypartCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 134 报告十二期

    private var completenessWeekdayWeekend: ReportDeepeningPhase12.CompletenessWeekdayWeekendCalendar {
        ReportDeepeningPhase12.completenessWeekdayWeekendCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveWeekdayWeekend: ReportDeepeningPhase12.ArchiveWeekdayWeekendCalendar {
        ReportDeepeningPhase12.archiveWeekdayWeekendCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 139 报告十三期

    private var completenessWeekday: ReportDeepeningPhase13.CompletenessWeekdayCalendar {
        ReportDeepeningPhase13.completenessWeekdayCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveWeekday: ReportDeepeningPhase13.ArchiveWeekdayCalendar {
        ReportDeepeningPhase13.archiveWeekdayCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 144 报告十四期

    private var completenessMonth: ReportDeepeningPhase14.CompletenessMonthCalendar {
        ReportDeepeningPhase14.completenessMonthCalendar(
            monthlyTrendInputs, now: Date())
    }

    private var archiveMonth: ReportDeepeningPhase14.ArchiveMonthCalendar {
        ReportDeepeningPhase14.archiveMonthCalendar(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 149 报告十五期

    private var completenessRecent: ReportDeepeningPhase15.CompletenessComparison {
        ReportDeepeningPhase15.completenessRecentComparison(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRecent: ReportDeepeningPhase15.ArchiveComparison {
        ReportDeepeningPhase15.archiveRecentComparison(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 154 报告十六期

    private var completenessRolling7: ReportDeepeningPhase16.CompletenessComparison {
        ReportDeepeningPhase16.completenessRolling7(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling7: ReportDeepeningPhase16.ArchiveComparison {
        ReportDeepeningPhase16.archiveRolling7(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 159 报告十七期

    private var completenessRolling14: ReportDeepeningPhase17.CompletenessComparison {
        ReportDeepeningPhase17.completenessRolling14(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling14: ReportDeepeningPhase17.ArchiveComparison {
        ReportDeepeningPhase17.archiveRolling14(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 164 报告十八期

    private var completenessRolling21: ReportDeepeningPhase18.CompletenessComparison {
        ReportDeepeningPhase18.completenessRolling21(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling21: ReportDeepeningPhase18.ArchiveComparison {
        ReportDeepeningPhase18.archiveRolling21(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 169 报告十九期

    private var completenessRolling28: ReportDeepeningPhase19.CompletenessComparison {
        ReportDeepeningPhase19.completenessRolling28(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling28: ReportDeepeningPhase19.ArchiveComparison {
        ReportDeepeningPhase19.archiveRolling28(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 174 报告二十期

    private var completenessRolling35: ReportDeepeningPhase20.CompletenessComparison {
        ReportDeepeningPhase20.completenessRolling35(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling35: ReportDeepeningPhase20.ArchiveComparison {
        ReportDeepeningPhase20.archiveRolling35(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 179 报告二十一期

    private var completenessRolling42: ReportDeepeningPhase21.CompletenessComparison {
        ReportDeepeningPhase21.completenessRolling42(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling42: ReportDeepeningPhase21.ArchiveComparison {
        ReportDeepeningPhase21.archiveRolling42(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 184 报告二十二期

    private var completenessRolling49: ReportDeepeningPhase22.CompletenessComparison {
        ReportDeepeningPhase22.completenessRolling49(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling49: ReportDeepeningPhase22.ArchiveComparison {
        ReportDeepeningPhase22.archiveRolling49(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 189 报告二十三期

    private var completenessRolling56: ReportDeepeningPhase23.CompletenessComparison {
        ReportDeepeningPhase23.completenessRolling56(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling56: ReportDeepeningPhase23.ArchiveComparison {
        ReportDeepeningPhase23.archiveRolling56(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 194 报告二十四期

    private var completenessRolling63: ReportDeepeningPhase24.CompletenessComparison {
        ReportDeepeningPhase24.completenessRolling63(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling63: ReportDeepeningPhase24.ArchiveComparison {
        ReportDeepeningPhase24.archiveRolling63(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 199 报告二十五期

    private var completenessRolling70: ReportDeepeningPhase25.CompletenessComparison {
        ReportDeepeningPhase25.completenessRolling70(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling70: ReportDeepeningPhase25.ArchiveComparison {
        ReportDeepeningPhase25.archiveRolling70(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 204 报告二十六期

    private var completenessRolling77: ReportDeepeningPhase26.CompletenessComparison {
        ReportDeepeningPhase26.completenessRolling77(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling77: ReportDeepeningPhase26.ArchiveComparison {
        ReportDeepeningPhase26.archiveRolling77(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 209 报告二十七期

    private var completenessRolling84: ReportDeepeningPhase27.CompletenessComparison {
        ReportDeepeningPhase27.completenessRolling84(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling84: ReportDeepeningPhase27.ArchiveComparison {
        ReportDeepeningPhase27.archiveRolling84(
            monthlyTrendInputs, now: Date())
    }


    // MARK: - Build 214 报告二十八期

    private var completenessRolling91: ReportDeepeningPhase28.CompletenessComparison {
        ReportDeepeningPhase28.completenessRolling91(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling91: ReportDeepeningPhase28.ArchiveComparison {
        ReportDeepeningPhase28.archiveRolling91(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 219 报告二十九期

    private var completenessRolling98: ReportDeepeningPhase29.CompletenessComparison {
        ReportDeepeningPhase29.completenessRolling98(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling98: ReportDeepeningPhase29.ArchiveComparison {
        ReportDeepeningPhase29.archiveRolling98(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 224 报告三十期

    private var completenessRolling105: ReportDeepeningPhase30.CompletenessComparison {
        ReportDeepeningPhase30.completenessRolling105(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling105: ReportDeepeningPhase30.ArchiveComparison {
        ReportDeepeningPhase30.archiveRolling105(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 229 报告三十一期

    private var completenessRolling112: ReportDeepeningPhase31.CompletenessComparison {
        ReportDeepeningPhase31.completenessRolling112(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling112: ReportDeepeningPhase31.ArchiveComparison {
        ReportDeepeningPhase31.archiveRolling112(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 234 报告三十二期

    private var completenessRolling119: ReportDeepeningPhase32.CompletenessComparison {
        ReportDeepeningPhase32.completenessRolling119(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling119: ReportDeepeningPhase32.ArchiveComparison {
        ReportDeepeningPhase32.archiveRolling119(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 239 报告三十三期

    private var completenessRolling126: ReportDeepeningPhase33.CompletenessComparison {
        ReportDeepeningPhase33.completenessRolling126(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling126: ReportDeepeningPhase33.ArchiveComparison {
        ReportDeepeningPhase33.archiveRolling126(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 244 报告三十四期

    private var completenessRolling133: ReportDeepeningPhase34.CompletenessComparison {
        ReportDeepeningPhase34.completenessRolling133(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling133: ReportDeepeningPhase34.ArchiveComparison {
        ReportDeepeningPhase34.archiveRolling133(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 249 报告三十五期

    private var completenessRolling140: ReportDeepeningPhase35.CompletenessComparison {
        ReportDeepeningPhase35.completenessRolling140(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling140: ReportDeepeningPhase35.ArchiveComparison {
        ReportDeepeningPhase35.archiveRolling140(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 254 报告三十六期

    private var completenessRolling147: ReportDeepeningPhase36.CompletenessComparison {
        ReportDeepeningPhase36.completenessRolling147(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling147: ReportDeepeningPhase36.ArchiveComparison {
        ReportDeepeningPhase36.archiveRolling147(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 259 报告三十七期收尾

    private var completenessRolling154: ReportDeepeningPhase37.CompletenessComparison {
        ReportDeepeningPhase37.completenessRolling154(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling154: ReportDeepeningPhase37.ArchiveComparison {
        ReportDeepeningPhase37.archiveRolling154(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 264 报告三十八期收尾

    private var completenessRolling161: ReportDeepeningPhase38.CompletenessComparison {
        ReportDeepeningPhase38.completenessRolling161(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling161: ReportDeepeningPhase38.ArchiveComparison {
        ReportDeepeningPhase38.archiveRolling161(
            monthlyTrendInputs, now: Date())
    }

    // MARK: - Build 269 报告三十九期收尾

    private var completenessRolling168: ReportDeepeningPhase39.CompletenessComparison {
        ReportDeepeningPhase39.completenessRolling168(
            monthlyTrendInputs, now: Date())
    }

    private var archiveRolling168: ReportDeepeningPhase39.ArchiveComparison {
        ReportDeepeningPhase39.archiveRolling168(
            monthlyTrendInputs, now: Date())
    }

    private var periodLabel: String {
        switch period {
        case .day: return "今日"
        case .week: return "近 7 天"
        case .month: return "近 30 天"
        default: return "时段报告"
        }
    }

    private var completenessItems: [ReportDeepening.CompletenessItem] {
        let report = (periodReport?.period == period) ? periodReport : nil
        let withData = report?.rows.filter {
            $0.result != "暂无可读取记录" && $0.result != "读取失败"
        }.count ?? 0
        let comparisons = monthlyComparisons
        let monthStart = Calendar.current.date(
            byAdding: .day, value: -30, to: Date()) ?? Date()
        return ReportDeepening.completeness(.init(
            periodReady: report != nil,
            periodRowsTotal: report?.rows.count ?? 0,
            periodRowsWithData: withData,
            weeklyMissing: weeklySummary.missingItems,
            monthlyMissing: monthlySummary.missingItems,
            trendSufficient: comparisons.filter(\.sufficient).count,
            trendTotal: comparisons.count,
            snapshotWithData: health.readings.count,
            snapshotTotal: HealthCatalog.all.count,
            failedMetricCount: health.failedMetricIDs.count,
            insightCount: health.insights.count,
            pulseSessions30: pulseSessions.filter { $0.date > monthStart }.count))
    }

    private var preExportCheck: ReportDeepening.PreExportCheck {
        ReportDeepening.preExportCheck(.init(
            periodReady: periodReport != nil,
            periodMatchesSelection: periodReport?.period == period,
            failedMetricCount: health.failedMetricIDs.count,
            missingItemCount: Set(weeklySummary.missingItems
                + monthlySummary.missingItems).count,
            lastRefreshedAt: health.lastRefreshedAt,
            now: Date()))
    }

    private func loadMonthlyTrendData() async {
        guard !ProcessInfo.processInfo.arguments
            .contains("-resetOnboardingForScreenshots") else { return }
        await health.loadSleepCalendarHistory()
        var loaded: [String: [TrendPoint]] = [:]
        var failed = false
        for id in ["stepCount", "restingHeartRate", "hrv"] {
            guard let metric = HealthCatalog.byID[id] else { continue }
            do {
                loaded[id] = try await HealthKitRepository().trend(metric, days: 731)
            } catch {
                failed = true
            }
        }
        if !loaded.isEmpty { monthlyTrends = loaded }
        monthlyTrendFailed = failed
    }

    private var weeklySummary: WeeklyHealthSummary.Result { summary(periodDays: 7) }
    private var monthlySummary: WeeklyHealthSummary.Result { summary(periodDays: 30) }

    /// 周报/月报同一生成器、同一数据来源，仅窗口不同。
    private func summary(periodDays: Int) -> WeeklyHealthSummary.Result {
        WeeklyHealthSummary.generate(.init(
            sleepHours: health.sleepHistory
                .filter { $0.hasRecord && !$0.isAnomalous }
                .map { .init(date: $0.date, value: Double($0.asleepMinutes) / 60) },
            steps: (health.trends["stepCount"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            restingHeartRate: (health.trends["restingHeartRate"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            hrvSDNN: (health.trends["hrv"] ?? [])
                .map { .init(date: $0.recordedAt, value: $0.value) },
            pulseSessions: pulseSessions), now: Date(), periodDays: periodDays)
    }

    private func loadPulseSessions() {
        do {
            let entries = try PulseLocalArchive.load().entries
            let grouped = Dictionary(grouping: entries) {
                Calendar.current.startOfDay(for: $0.optical.end)
            }
            pulseSessions = grouped.values.compactMap { dayEntries in
                guard let entry = dayEntries.max(by: { $0.optical.end < $1.optical.end })
                else { return nil }
                let primary = PulseConstitutionTendency.evaluate(.init(
                    rate: entry.optical.rate,
                    intervalCV: entry.optical.coefficientOfVariation))?.primary.name
                return WeeklyHealthSummary.PulseSession(
                    date: entry.optical.end, primary: primary)
            }.sorted { $0.date < $1.date }
        } catch {
            pulseSessions = []
        }
    }
}
