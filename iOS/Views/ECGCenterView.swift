import HealthCore
import SwiftUI

struct ECGCenterView: View {
    @EnvironmentObject private var health: HealthViewModel

    var body: some View {
        List {
            if !health.isHealthAvailable {
                EmptyHealthState(title: "设备无法读取 ECG", detail: "请在支持 Apple 健康的 iPhone 上查看。")
            } else if health.isLoading && health.ecgs.isEmpty {
                ProgressView("读取心电记录…")
                    .frame(maxWidth: .infinity, minHeight: 216)
            } else if health.ecgReadFailed {
                EmptyHealthState(title: "心电记录读取失败", detail: "请解锁 iPhone 后下拉刷新。")
            } else if health.ecgs.isEmpty {
                EmptyHealthState(title: "最近 90 天没有心电记录", detail: "可能是这段时间没用手表测心电图，或记录还没同步、没授权读取。没有记录不代表心脏正常，只是没数据。")
            } else {
                let stats = ECGHistoryStatistics.summarize(records: health.ecgs)
                Section {
                    HStack(alignment: .top, spacing: 19) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(width: 58, height: 58)
                            .background(Color.red.opacity(0.22), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 19, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.16))
                            }
                            .accessibilityHidden(true)
                        Text(stats.summaryLine)
                            .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.65)
                            .lineSpacing(8)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 11)
                    if let latest = stats.latest {
                        LabeledContent("最近一次", value: ChineseDateTime.full(latest.recordedAt))
                            .monospacedDigit()
                        if let age = stats.latestAgeText {
                            LabeledContent("距今", value: age)
                                .monospacedDigit()
                        }
                        if let interval = stats.latestIntervalText {
                            LabeledContent("与上一次", value: interval)
                                .monospacedDigit()
                        } else {
                            LabeledContent("与上一次", value: "只有这一条，无从比较")
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("最近 90 天概览")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                }
                Section {
                    ForEach(stats.rows) { row in
                        LabeledContent(row.classification, value: row.lineText)
                            .monospacedDigit()
                    }
                } header: {
                    Text("Apple 系统分类 · 共 \(stats.totalCount) 条")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("统计最近 90 个本地自然日内可读取的记录，每次测量计一条，占比为该分类条数除以总条数。分类是苹果系统对单次测量的标注，这里只计数，不作诊断。")
                        .lineSpacing(7)
                }
                Section {
                    let change = ECGClassificationChange.compare(records: health.ecgs)
                    Text(change.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(change.rows) { row in
                        LabeledContent(row.classification, value: row.lineText)
                            .monospacedDigit()
                    }
                } header: {
                    Text("分类构成变化 · 近 30 天对照前 30 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("只比苹果系统分类的条数与占比增减，不解释分类含义；条数少时占比波动大。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-change")
                Section {
                    Text(ECGMeasurementCadence.summarize(records: health.ecgs).lineText)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    Text(ECGHeartRateHistory.summarize(records: health.ecgs).lineText)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                } header: {
                    Text("测量节奏与心电心率 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("节奏只描述测量行为；心率是每次测量当下的平均，不代表全天水平，也不作诊断。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-cadence-history")
                Section {
                    let weekly = ECGWeeklyCalendar.summarize(records: health.ecgs)
                    Text(weekly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekly.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(week.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量节奏周历 · 最近 8 周")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("按自然周数条数；本周还没过完，单独标「本周至今」，不与整周比多少。没测的周只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-weekly-calendar")
                Section {
                    let monthly = ECGMonthlyComparison.compare(records: health.ecgs)
                    Text(monthly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(monthly.rows) { row in
                        LabeledContent(row.classification, value: row.lineText)
                            .monospacedDigit()
                    }
                } header: {
                    Text("分类构成月对比 · 本月至今对照上月")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("本月还没过完，条数不能直接比多少；只比苹果系统分类的占比构成，不解释分类含义、不作诊断。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-monthly-comparison")
                Section {
                    let distribution = ECGHeartRateDistribution.summarize(records: health.ecgs)
                    Text(distribution.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(distribution.bands) { band in
                        LabeledContent("\(band.label) 次/分", value: band.lineText)
                            .foregroundStyle(band.count == 0 ? .secondary : .primary)
                            .monospacedDigit()
                    }
                } header: {
                    Text("心电心率分布 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("每次测量当下平均心率的落带计数，带宽只是计数刻度，不代表正常或异常区间；只数分布，不判断快慢好坏、不作诊断。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-hr-distribution")
                Section {
                    let regularity = ECGIntervalRegularity.summarize(records: health.ecgs)
                    Text(regularity.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(regularity.buckets) { bucket in
                        LabeledContent(bucket.label, value: bucket.lineText)
                            .foregroundStyle(bucket.count == 0 ? .secondary : .primary)
                            .monospacedDigit()
                    }
                } header: {
                    Text("测量间隔规律 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("相邻两次测量的间隔按整天归档（1–3 天指满 1 天、不足 4 天，余类推）。间隔只描述测量节奏，不评价该不该测；有不适请及时就医，不要等测量节奏。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-interval-regularity")
                Section {
                    let seasonal = ECGClassificationSeasonalTrend.summarize(records: health.ecgs)
                    Text(seasonal.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(seasonal.seasons.reversed()) { season in
                        Text(season.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(season.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类季节趋势 · 最近五季")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("按自然季数苹果系统分类的条数与占比构成，只计数、不解释分类含义、不作诊断。本页只读近 90 天记录，更早的季节可能只有部分记录，「没有记录」不等于当时没测，更不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-seasonal")
                Section {
                    let timeOfDay = ECGMeasurementTimeOfDay.summarize(records: health.ecgs)
                    Text(timeOfDay.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(timeOfDay.periods) { period in
                        LabeledContent(period.label, value: period.lineText)
                            .foregroundStyle(period.count == 0 ? .secondary : .primary)
                            .monospacedDigit()
                    }
                } header: {
                    Text("测量时段规律 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("凌晨 0–6 时、上午 6–12 时、下午 12–18 时、晚上 18–24 时。时段只描述测量习惯，不评价该不该测；有不适请及时就医，不要等时段。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-time-of-day")
                Section {
                    let weekly = ECGMeasurementWeeklyCalendar.summarize(records: health.ecgs)
                    Text(weekly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekly.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(week.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量周历 · 8 个完整周与本周至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("按自然周数条数、有测天数与工作日/周末分布；本周还没过完，单独标「本周至今」，不与整周比。没测的周只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-weekly-calendar")
                Section {
                    let age = ECGClassificationAgeDistribution.summarize(records: health.ecgs)
                    Text(age.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(age.rows) { row in
                        LabeledContent(row.classification, value: row.lineText)
                            .monospacedDigit()
                    }
                } header: {
                    Text("分类年龄分布 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("每个苹果系统分类最近一条距今多久、记录按年龄如何分布，只计数、不解释分类含义、不作诊断。年龄只说明记录新不新，某类久没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-age-distribution")
                Section {
                    let weekly = ECGClassificationWeeklyCalendar.summarize(records: health.ecgs)
                    Text(weekly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekly.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(week.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类周历 · 8 个完整周与本周至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("按自然周数苹果系统分类的构成：条数、出现几类、最多的一类占多少，只计数、不解释分类含义、不作诊断。本周还没过完，单独标「本周至今」，不与整周比；某类一周没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-weekly-calendar")
                Section {
                    let age = ECGMeasurementAgeDistribution.summarize(records: health.ecgs)
                    Text(age.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(age.buckets) { bucket in
                        LabeledContent(bucket.label, value: bucket.lineText)
                            .foregroundStyle(bucket.count == 0 ? .secondary : .primary)
                            .monospacedDigit()
                    }
                } header: {
                    Text("测量年龄分布 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("全部记录按距今多久分档，只说明记录新不新，不代表身体好坏。本页只读近 90 天，90 天及以上档通常只有临界的少数记录；没有记录不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-age-distribution")
                Section {
                    let ageWeekly = ECGClassificationAgeWeeklyCalendar.summarize(records: health.ecgs)
                    Text(ageWeekly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(ageWeekly.rows) { row in
                        LabeledContent(row.classification, value: row.lineText)
                            .monospacedDigit()
                    }
                } header: {
                    Text("分类年龄周历 · 近 90 天")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("每个苹果系统分类最近一条落在第几周，只计数、不解释分类含义、不作诊断。某类久没出现不代表心脏正常，也不代表它不会再出现。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-age-weekly-calendar")
                Section {
                    let split = ECGMeasurementWeeklySplit.summarize(records: health.ecgs)
                    Text(split.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(split.weeks.reversed()) { week in
                        Text(week.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(week.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量周历拆分 · 工作日与周末")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐周拆工作日与周末的条数和有测天数，只描述测量习惯，不证明工作或休息是原因。本周还没过完，单独标「本周至今」，不与整周比；没测的周只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-weekly-split")
                Section {
                    let monthly = ECGClassificationMonthlyCalendar.summarize(records: health.ecgs)
                    Text(monthly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(monthly.months.reversed()) { month in
                        Text(month.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(month.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类月历 · 前两个完整月与本月至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐月数苹果系统分类的构成：条数、出现几类、最多的一类占多少，只计数、不解释分类含义、不作诊断。本页只读近 90 天，最早那个完整月的月初几天可能不在数据里；本月还没过完，不与整月比，某类某月没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-monthly-calendar")
                Section {
                    let monthly = ECGMeasurementMonthlyCalendar.summarize(records: health.ecgs)
                    Text(monthly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(monthly.months.reversed()) { month in
                        Text(month.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(month.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量月历 · 前两个完整月与本月至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐月条数、有测天数与工作日/周末、上下半月拆分，只描述测量习惯，不评价该不该测。本页只读近 90 天，最早那个完整月的月初几天可能不在数据里；本月还没过完，不与整月比，没测的月只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-monthly-calendar")
                Section {
                    let quarterly = ECGClassificationQuarterlyCalendar.summarize(records: health.ecgs)
                    Text(quarterly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(quarterly.quarters.reversed()) { quarter in
                        Text(quarter.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(quarter.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类季度 · 上一完整季度与本季至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐季数苹果系统分类的构成：条数、出现几类、最多的一类占多少与季内三月条数，只计数、不解释分类含义、不作诊断。本页只读近 90 天，上一完整季度只有季末一小段可能在数据里、条数会被明显低估，两季不比多少；本季还没过完，不与整季比，某类一季没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-quarterly-calendar")
                Section {
                    let quarterly = ECGMeasurementQuarterlyCalendar.summarize(records: health.ecgs)
                    Text(quarterly.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(quarterly.quarters.reversed()) { quarter in
                        Text(quarter.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(quarter.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量季度 · 上一完整季度与本季至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐季条数、有测天数与工作日/周末、季内三月拆分，只描述测量习惯，不评价该不该测。本页只读近 90 天，上一完整季度只有季末一小段可能在数据里、条数会被明显低估，两季不比多少；本季还没过完，不与整季比，没测的季只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-quarterly-calendar")
                Section {
                    let annual = ECGClassificationAnnualCalendar.summarize(records: health.ecgs)
                    Text(annual.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(annual.years.reversed()) { year in
                        Text(year.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(year.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类年度 · 上一年与本年至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐年数苹果系统分类的构成：条数、出现几类、最多的一类占多少与年内四季条数，只计数、不解释分类含义、不作诊断。本页只读近 90 天，上一年基本落在读取窗外、条数会被明显低估甚至为零，两年不比多少；本年还没过完，不与整年比，某类一年没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-annual-calendar")
                Section {
                    let annual = ECGMeasurementAnnualCalendar.summarize(records: health.ecgs)
                    Text(annual.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(annual.years.reversed()) { year in
                        Text(year.lineText(calendar: .current))
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(year.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量年度 · 上一年与本年至今")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("逐年条数、有测天数与工作日/周末、年内四季拆分，只描述测量习惯，不评价该不该测。本页只读近 90 天，上一年基本落在读取窗外、条数会被明显低估甚至为零，两年不比多少；本年还没过完，不与整年比，没测的年只说明没测，不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-annual-calendar")
                Section {
                    let daypart = ECGClassificationDaypartCalendar.summarize(records: health.ecgs)
                    Text(daypart.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(daypart.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类时段 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("晨间 6–12 时、午间 12–18 时、晚间 18–24 时、夜间 0–6 时，今天还没过完完整日不计入。逐时段数苹果系统分类的构成：条数、占全部比例、出现几类、最多的一类占该时段多少，只计数、不解释分类含义、不作诊断；时段差只提示记录构成与测量习惯，不证明身体变化，某类某个时段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-daypart-calendar")
                Section {
                    let daypart = ECGMeasurementDaypartCalendar.summarize(records: health.ecgs)
                    Text(daypart.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(daypart.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量时段 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("晨间 6–12 时、午间 12–18 时、晚间 18–24 时、夜间 0–6 时，今天还没过完完整日不计入。逐时段条数、有测天数与工作日/周末拆分，只描述测量习惯，不评价该不该测；某个时段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等时段。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-daypart-calendar")
                Section {
                    let weekdayWeekend = ECGClassificationWeekdayWeekendCalendar.summarize(records: health.ecgs)
                    Text(weekdayWeekend.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekdayWeekend.sides) { side in
                        Text(side.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(side.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类工作日周末 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("工作日为周一至周五、周末为周六与周日，只按星期几分，法定节假日与调休不识别，今天还没过完完整日不计入。逐边数苹果系统分类的构成：条数、占全部比例、出现几类、最多的一类占该边多少，只计数、不解释分类含义、不作诊断；两边天数不同，条数不直接比多少，某类某一边没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-weekday-weekend-calendar")
                Section {
                    let weekdayWeekend = ECGMeasurementWeekdayWeekendCalendar.summarize(records: health.ecgs)
                    Text(weekdayWeekend.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekdayWeekend.sides) { side in
                        Text(side.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(side.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量工作日周末 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("工作日为周一至周五、周末为周六与周日，只按星期几分，法定节假日与调休不识别，今天还没过完完整日不计入。逐边条数与有测天数，只描述测量习惯，不评价该不该测；两边天数不同，条数不直接比多少，看有测天数占该边天数，某一边没测只说明没测，不代表心脏正常。有不适请及时就医，不要等工作日或周末。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-weekday-weekend-calendar")
                Section {
                    let weekday = ECGClassificationWeekdayCalendar.summarize(records: health.ecgs)
                    Text(weekday.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekday.days) { day in
                        Text(day.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(day.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类星期几 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("周一至周日逐天列，只按星期几分，法定节假日与调休不识别，今天还没过完完整日不计入。逐天数苹果系统分类的构成：条数、占全部比例、出现几类、最多的一类占该天多少，只计数、不解释分类含义、不作诊断；各星期在窗口内的天数不同，条数不直接比多少，某类某天没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-weekday-calendar")
                Section {
                    let weekday = ECGMeasurementWeekdayCalendar.summarize(records: health.ecgs)
                    Text(weekday.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(weekday.days) { day in
                        Text(day.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(day.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量星期几 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("周一至周日逐天列，只按星期几分，法定节假日与调休不识别，今天还没过完完整日不计入。逐天条数与有测天数，只描述测量习惯，不评价该不该测；各星期在窗口内的天数不同，条数不直接比多少，看有测天数占窗口内该星期天数，某天没测只说明没测，不代表心脏正常。有不适请及时就医，不要等星期几。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-weekday-calendar")
                Section {
                    let month = ECGClassificationMonthCalendar.summarize(records: health.ecgs)
                    Text(month.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(month.months) { entry in
                        Text(entry.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(entry.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类月份 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("一月至十二月逐月列，不同年份的同月合并，今天还没过完完整日不计入；90 天读窗只覆盖窗口内月份，窗外月份自然缺失、不是没有记录。逐月数苹果系统分类的构成：条数、占全部比例、出现几类、最多的一类占该月多少，只计数、不解释分类含义、不作诊断；各月在窗口内的天数不同，条数和占比不直接比多少，某类某月没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-month-calendar")
                Section {
                    let month = ECGMeasurementMonthCalendar.summarize(records: health.ecgs)
                    Text(month.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(month.months) { entry in
                        Text(entry.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(entry.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量月份 · 近 90 个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("一月至十二月逐月列，不同年份的同月合并，今天还没过完完整日不计入；90 天读窗只覆盖窗口内月份，窗外月份自然缺失、不是没有记录。逐月条数与有测天数，只描述测量习惯，不评价该不该测；各月在窗口内的天数不同，条数和占比不直接比多少，看有测天数占窗口内该月天数，某月没测只说明没测，不代表心脏正常。有不适请及时就医，不要等月份。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-month-calendar")
                Section {
                    let rolling = ECGClassificationRolling30.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近30天对照 · 近60个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近30个完整日与此前30个完整日滚动对照，不按自然月切分，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；两段条数不同时占比易被单次测量左右，某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling30")
                Section {
                    let rolling = ECGMeasurementRolling30.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近30天对照 · 近60个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近30个完整日与此前30个完整日滚动对照，不按自然月切分，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling30")
                Section {
                    let rolling = ECGClassificationRolling7.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近7天对照 · 近14个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近7个完整日与此前7个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照不同，窗口更短，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段只有 7 天，占比更易被单次测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling7")
                Section {
                    let rolling = ECGMeasurementRolling7.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近7天对照 · 近14个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近7个完整日与此前7个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照不同，窗口更短，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段只有 7 天，占比更易被单次测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling7")
                Section {
                    let rolling = ECGClassificationRolling14.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近14天对照 · 近28个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近14个完整日与此前14个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照不同，窗口介于近7天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段 14 天，比 7 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续几次测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling14")
                Section {
                    let rolling = ECGMeasurementRolling14.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近14天对照 · 近28个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近14个完整日与此前14个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照不同，窗口介于近7天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段 14 天，比 7 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续几次测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling14")
                Section {
                    let rolling = ECGClassificationRolling21.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近21天对照 · 近42个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近21个完整日与此前21个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照不同，窗口介于近14天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段 21 天，比 14 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一周左右的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling21")
                Section {
                    let rolling = ECGMeasurementRolling21.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近21天对照 · 近42个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近21个完整日与此前21个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照不同，窗口介于近14天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，两段都在读窗内。每段 21 天，比 14 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一周左右的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling21")
                Section {
                    let rolling = ECGClassificationRolling28.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近28天对照 · 近56个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近28个完整日与此前28个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照不同，窗口介于近21天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 56 天对照窗，两段都在读窗内。每段 28 天约四周，比 21 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一两周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling28")
                Section {
                    let rolling = ECGMeasurementRolling28.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近28天对照 · 近56个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近28个完整日与此前28个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照不同，窗口介于近21天与近30天之间，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 56 天对照窗，两段都在读窗内。每段 28 天约四周，比 21 天窗稍稳、比 30 天窗更贴近最近，占比仍可能被连续一两周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling28")
                Section {
                    let rolling = ECGClassificationRolling35.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近35天对照 · 近70个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近35个完整日与此前35个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照不同，窗口长于近28天与近30天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 70 天对照窗，两段都在读窗内。每段 35 天约五周，比 28 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续两三周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling35")
                Section {
                    let rolling = ECGMeasurementRolling35.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近35天对照 · 近70个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近35个完整日与此前35个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照不同，窗口长于近28天与近30天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 70 天对照窗，两段都在读窗内。每段 35 天约五周，比 28 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续两三周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling35")
                Section {
                    let rolling = ECGClassificationRolling42.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近42天对照 · 近84个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近42个完整日与此前42个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照不同，窗口长于近28天、近30天与近35天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 84 天对照窗，两段都在读窗内。每段 42 天约六周，比 35 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续三四周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling42")
                Section {
                    let rolling = ECGMeasurementRolling42.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近42天对照 · 近84个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近42个完整日与此前42个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照不同，窗口长于近28天、近30天与近35天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖 84 天对照窗，两段都在读窗内。每段 42 天约六周，比 35 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续三四周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling42")
                Section {
                    let rolling = ECGClassificationRolling49.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近49天对照 · 近98个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近49个完整日与此前49个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照不同，窗口长于近28天、近30天、近35天与近42天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 98 天对照窗，此前49天最前面 8 天可能读不到，此前段可能低估。每段 49 天约七周，比 42 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续四五周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling49")
                Section {
                    let rolling = ECGMeasurementRolling49.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近49天对照 · 近98个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近49个完整日与此前49个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照不同，窗口长于近28天、近30天、近35天与近42天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 98 天对照窗，此前49天最前面 8 天可能读不到，此前段可能低估。每段 49 天约七周，比 42 天窗稍稳、比 30 天窗记录更多但略不贴近最近，占比仍可能被连续四五周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling49")
                Section {
                    let rolling = ECGClassificationRolling56.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近56天对照 · 近112个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近56个完整日与此前56个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照不同，窗口长于近28天、近30天、近35天、近42天与近49天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 112 天对照窗，此前56天最前面 22 天可能读不到，此前段可能低估。每段 56 天约八周，比 49 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续五六周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling56")
                Section {
                    let rolling = ECGMeasurementRolling56.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近56天对照 · 近112个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近56个完整日与此前56个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照不同，窗口长于近28天、近30天、近35天、近42天与近49天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 112 天对照窗，此前56天最前面 22 天可能读不到，此前段可能低估。每段 56 天约八周，比 49 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续五六周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling56")
                Section {
                    let rolling = ECGClassificationRolling63.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近63天对照 · 近126个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近63个完整日与此前63个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天与近56天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 126 天对照窗，此前63天最前面 36 天可能读不到，此前段可能低估。每段 63 天约九周，比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续六七周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling63")
                Section {
                    let rolling = ECGMeasurementRolling63.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近63天对照 · 近126个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近63个完整日与此前63个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天与近56天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 126 天对照窗，此前63天最前面 36 天可能读不到，此前段可能低估。每段 63 天约九周，比 56 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续六七周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling63")
                Section {
                    let rolling = ECGClassificationRolling70.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近70天对照 · 近140个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近70个完整日与此前70个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天与近63天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 140 天对照窗，此前70天最前面 50 天可能读不到，此前段可能低估。每段 70 天约十周，比 63 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续七八周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling70")
                Section {
                    let rolling = ECGMeasurementRolling70.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近70天对照 · 近140个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近70个完整日与此前70个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天与近63天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 140 天对照窗，此前70天最前面 50 天可能读不到，此前段可能低估。每段 70 天约十周，比 63 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续七八周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling70")
                Section {
                    let rolling = ECGClassificationRolling77.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近77天对照 · 近154个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近77个完整日与此前77个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天与近70天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 154 天对照窗，此前77天最前面 64 天可能读不到，此前段可能低估。每段 77 天约十一周，比 70 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续八九周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling77")
                Section {
                    let rolling = ECGMeasurementRolling77.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近77天对照 · 近154个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近77个完整日与此前77个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天与近70天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 154 天对照窗，此前77天最前面 64 天可能读不到，此前段可能低估。每段 77 天约十一周，比 70 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续八九周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling77")
                Section {
                    let rolling = ECGClassificationRolling84.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近84天对照 · 近168个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近84个完整日与此前84个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天与近77天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 168 天对照窗，此前84天最前面 78 天可能读不到，此前段可能低估。每段 84 天约十二周，比 77 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续九十周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling84")
                Section {
                    let rolling = ECGMeasurementRolling84.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近84天对照 · 近168个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近84个完整日与此前84个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天与近77天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 168 天对照窗，此前84天最前面 78 天可能读不到，此前段可能低估。每段 84 天约十二周，比 77 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续九十周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling84")
                Section {
                    let rolling = ECGClassificationRolling91.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近91天对照 · 近182个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近91个完整日与此前91个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天与近84天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 182 天对照窗，此前91天最前面 92 天可能读不到，此前段可能低估。每段 91 天约十三周，比 84 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十十一周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling91")
                Section {
                    let rolling = ECGMeasurementRolling91.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近91天对照 · 近182个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近91个完整日与此前91个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天与近84天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 182 天对照窗，此前91天最前面 92 天可能读不到，此前段可能低估。每段 91 天约十三周，比 84 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十十一周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling91")
                Section {
                    let rolling = ECGClassificationRolling98.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近98天对照 · 近196个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近98个完整日与此前98个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天与近91天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 196 天对照窗，此前98天最前面 106 天可能读不到，此前段可能低估。每段 98 天约十四周，比 91 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十一十二周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling98")
                Section {
                    let rolling = ECGMeasurementRolling98.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近98天对照 · 近196个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近98个完整日与此前98个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天与近91天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 196 天对照窗，此前98天最前面 106 天可能读不到，此前段可能低估。每段 98 天约十四周，比 91 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十一十二周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling98")
                Section {
                    let rolling = ECGClassificationRolling105.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近105天对照 · 近210个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近105个完整日与此前105个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天与近98天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 210 天对照窗，此前105天最前面 120 天可能读不到，此前段可能低估。每段 105 天约十五周，比 98 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十二十三周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling105")
                Section {
                    let rolling = ECGMeasurementRolling105.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近105天对照 · 近210个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近105个完整日与此前105个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天与近98天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 210 天对照窗，此前105天最前面 120 天可能读不到，此前段可能低估。每段 105 天约十五周，比 98 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十二十三周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling105")
                Section {
                    let rolling = ECGClassificationRolling112.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近112天对照 · 近224个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近112个完整日与此前112个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天与近105天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 224 天对照窗，此前112天最前面 134 天可能读不到，此前段可能低估。每段 112 天约十六周，比 105 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十三十四周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling112")
                Section {
                    let rolling = ECGMeasurementRolling112.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近112天对照 · 近224个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近112个完整日与此前112个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天与近105天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 224 天对照窗，此前112天最前面 134 天可能读不到，此前段可能低估。每段 112 天约十六周，比 105 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十三十四周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling112")
                Section {
                    let rolling = ECGClassificationRolling119.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近119天对照 · 近238个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近119个完整日与此前119个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天与近112天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 238 天对照窗，此前119天最前面 148 天可能读不到，此前段可能低估。每段 119 天约十七周，比 112 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十四十五周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling119")
                Section {
                    let rolling = ECGMeasurementRolling119.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近119天对照 · 近238个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近119个完整日与此前119个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天与近112天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 238 天对照窗，此前119天最前面 148 天可能读不到，此前段可能低估。每段 119 天约十七周，比 112 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十四十五周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling119")
                Section {
                    let rolling = ECGClassificationRolling126.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近126天对照 · 近252个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近126个完整日与此前126个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天与近119天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 252 天对照窗，此前126天最前面 162 天可能读不到，此前段可能低估。每段 126 天约十八周，比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十五十六周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling126")
                Section {
                    let rolling = ECGMeasurementRolling126.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近126天对照 · 近252个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近126个完整日与此前126个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天与近119天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 252 天对照窗，此前126天最前面 162 天可能读不到，此前段可能低估。每段 126 天约十八周，比 119 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十五十六周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling126")
                Section {
                    let rolling = ECGClassificationRolling133.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近133天对照 · 近266个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近133个完整日与此前133个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天与近126天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 266 天对照窗，此前133天最前面 176 天可能读不到，此前段可能低估。每段 133 天约十九周，比 126 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十六十七周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling133")
                Section {
                    let rolling = ECGMeasurementRolling133.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近133天对照 · 近266个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近133个完整日与此前133个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天与近126天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 266 天对照窗，此前133天最前面 176 天可能读不到，此前段可能低估。每段 133 天约十九周，比 126 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十六十七周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling133")
                Section {
                    let rolling = ECGClassificationRolling140.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近140天对照 · 近280个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近140个完整日与此前140个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天与近133天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 280 天对照窗，此前140天最前面 190 天可能读不到，此前段可能低估。每段 140 天约二十周，比 133 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十七十八周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling140")
                Section {
                    let rolling = ECGMeasurementRolling140.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近140天对照 · 近280个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近140个完整日与此前140个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天与近133天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 280 天对照窗，此前140天最前面 190 天可能读不到，此前段可能低估。每段 140 天约二十周，比 133 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十七十八周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling140")
                Section {
                    let rolling = ECGClassificationRolling147.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近147天对照 · 近294个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近147个完整日与此前147个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天与近140天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 294 天对照窗，此前147天最前面 204 天可能读不到，此前段可能低估。每段 147 天约二十一周，比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十八十九周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling147")
                Section {
                    let rolling = ECGMeasurementRolling147.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近147天对照 · 近294个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近147个完整日与此前147个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天与近140天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 294 天对照窗，此前147天最前面 204 天可能读不到，此前段可能低估。每段 147 天约二十一周，比 140 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十八十九周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling147")
                Section {
                    let rolling = ECGClassificationRolling154.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近154天对照 · 近308个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近154个完整日与此前154个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天与近147天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 308 天对照窗，此前154天最前面 218 天可能读不到，此前段可能低估。每段 154 天约二十二周，比 147 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十九二十周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling154")
                Section {
                    let rolling = ECGMeasurementRolling154.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近154天对照 · 近308个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近154个完整日与此前154个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天与近147天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 308 天对照窗，此前154天最前面 218 天可能读不到，此前段可能低估。每段 154 天约二十二周，比 147 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续十九二十周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling154")
                Section {
                    let rolling = ECGClassificationRolling161.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近161天对照 · 近322个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近161个完整日与此前161个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天与近154天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 322 天对照窗，此前161天最前面 232 天可能读不到，此前段可能低估。每段 161 天约二十三周，比 154 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二十一周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling161")
                Section {
                    let rolling = ECGMeasurementRolling161.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近161天对照 · 近322个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近161个完整日与此前161个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天与近154天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 322 天对照窗，此前161天最前面 232 天可能读不到，此前段可能低估。每段 161 天约二十三周，比 154 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二十一周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling161")
                Section {
                    let rolling = ECGClassificationRolling168.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近168天对照 · 近336个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近168个完整日与此前168个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天与近161天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 336 天对照窗，此前168天最前面 246 天可能读不到，此前段可能低估。每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling168")
                Section {
                    let rolling = ECGMeasurementRolling168.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近168天对照 · 近336个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近168个完整日与此前168个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天与近161天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 336 天对照窗，此前168天最前面 246 天可能读不到，此前段可能低估。每段 168 天约二十四周，比 161 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十一二十二周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling168")
                Section {
                    let rolling = ECGClassificationRolling175.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("分类近175天对照 · 近350个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近175个完整日与此前175个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天与近168天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 350 天对照窗，此前175天最前面 260 天可能读不到，此前段可能低估。每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二二十三周的测量左右，只看个大概。逐段数苹果系统分类的构成：条数、出现几类、最多的一类占该段多少，只计数、不解释分类含义、不作诊断；某类某段没出现不代表心脏正常。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-classification-rolling175")
                Section {
                    let rolling = ECGMeasurementRolling175.summarize(records: health.ecgs)
                    Text(rolling.summaryLine)
                        .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                        .lineSpacing(7)
                    ForEach(rolling.segments) { segment in
                        Text(segment.lineText)
                            .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                            .lineSpacing(6)
                            .foregroundStyle(segment.count == 0 ? .secondary : .primary)
                    }
                } header: {
                    Text("测量近175天对照 · 近350个完整日")
                        .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        .foregroundStyle(.primary)
                } footer: {
                    Text("近175个完整日与此前175个完整日滚动对照，不按自然周切分，与周历、十五期近30天对照、十六期近7天对照、十七期近14天对照、十八期近21天对照、十九期近28天对照、二十期近35天对照、二十一期近42天对照、二十二期近49天对照、二十三期近56天对照、二十四期近63天对照、二十五期近70天对照、二十六期近77天对照、二十七期近84天对照、二十八期近91天对照、二十九期近98天对照、三十期近105天对照、三十一期近112天对照、三十二期近119天对照、三十三期近126天对照、三十四期近133天对照、三十五期近140天对照、三十六期近147天对照、三十七期近154天对照、三十八期近161天对照、三十九期近168天对照不同，窗口长于近28天、近30天、近35天、近42天、近49天、近56天、近63天、近70天、近77天、近84天、近91天、近98天、近105天、近112天、近119天、近126天、近133天、近140天、近147天、近154天、近161天与近168天，今天还没过完完整日不计入；心电只读近 90 个完整日，90 天读窗覆盖不了 350 天对照窗，此前175天最前面 260 天可能读不到，此前段可能低估。每段 175 天约二十五周，比 168 天窗稍稳、比 30 天窗记录更多但更不贴近最近，占比仍可能被连续二十二二十三周的测量左右，只看个大概。逐段条数与有测天数，只描述测量习惯，不评价该不该测；某段没测只说明没测，不代表心脏正常。有不适请及时就医，不要等对照窗口。")
                        .lineSpacing(7)
                }
                .accessibilityIdentifier("ecg-measurement-rolling175")
                Section("历史记录") {
                    ForEach(health.ecgs.sorted { $0.recordedAt > $1.recordedAt }) { record in
                        NavigationLink {
                            ECGDetailView(ecg: record)
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(record.classification).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                                Text(ChineseDateTime.full(record.recordedAt))
                                    .font(.subheadline.weight(.medium).monospacedDigit()).tracking(-0.2)
                                    .foregroundStyle(.secondary)
                                if let source = record.source {
                                    Text(source).font(.footnote.weight(.medium)).tracking(-0.1).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 9)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(30)
        .listRowSeparatorTint(Color.secondary.opacity(0.06))
        .monospacedDigit()
        .tint(.red)
        .navigationTitle("心电中心")
        .refreshable { await health.refresh() }
        .task {
            if health.lastRefreshedAt == nil && !health.isLoading {
                await health.refresh()
            }
        }
    }
}
