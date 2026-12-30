import SwiftUI
import UIKit
import AVFoundation
import HealthCore

/// 设置与隐私。Build 75 线B 深化：
/// - 授权状态自检：健康四态 + 相机权限逐项陈述并给处理入口
///   （此前只有两个布尔量，相机被拒在设置页完全看不见）；
/// - 数据覆盖一览：35 项指标有记录/暂无/读取失败计数与逐项清单；
/// - 存储占用与清理：已知数据目录大小 + 临时文件清理
///   （只删导出/下载的临时产物，用户数据永不触碰）。
struct SettingsView: View {
    @EnvironmentObject private var health: HealthViewModel
    @EnvironmentObject private var journal: JournalStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("themePreference") private var themePreference: AppThemePreference = .system
    // Build 79：通知偏好只存本机，不申请系统通知权限、不承诺送达。
    @AppStorage("notifyPulseReminder") private var notifyPulseReminder = false
    @AppStorage("notifyWeeklyReport") private var notifyWeeklyReport = false
    @AppStorage("notifyUpdate") private var notifyUpdate = true
    @AppStorage("notifyQuietStartHour") private var notifyQuietStartHour = 23
    @AppStorage("notifyQuietEndHour") private var notifyQuietEndHour = 7
    // Build 84 设置二期：目标自定义与单位偏好，只存本机。
    @AppStorage("goalSleepMinutes") private var goalSleepMinutes = CustomGoals.defaultSleepMinutes
    @AppStorage("goalSteps") private var goalSteps = CustomGoals.defaultSteps
    @AppStorage("goalActiveEnergyKcal") private var goalActiveEnergyKcal = CustomGoals.defaultActiveEnergyKcal
    @AppStorage("unitDistance") private var unitDistance: DistanceUnit = .kilometer
    @AppStorage("unitWeight") private var unitWeight: WeightUnit = .kilogram
    @AppStorage("unitTemperature") private var unitTemperature: TemperatureUnit = .celsius
    // Build 94 设置四期：读报告页同一份本机导出历史，只看时间不含健康数值。
    @AppStorage("reportExportHistory") private var exportHistoryJSON = ""
    @State private var showDeleteConfirmation = false
    @State private var cameraStatus: CameraAccessStatus = .notDetermined
    @State private var storageSummary: StorageSummary?
    @State private var showCleanConfirmation = false
    @State private var cleanupMessage: String?

    private var versionText: String {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            return "版本信息不可用"
        }
        return "\(version)（Build \(build)）"
    }

    private var currentBuildNumber: Int? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
            .flatMap(Int.init)
    }

    private var notificationPreferences: NotificationPreferences {
        NotificationPreferences(
            pulseReminder: notifyPulseReminder,
            weeklyReportReminder: notifyWeeklyReport,
            updateReminder: notifyUpdate,
            quietStartHour: notifyQuietStartHour,
            quietEndHour: notifyQuietEndHour)
    }

    private var customGoals: CustomGoals {
        CustomGoals(sleepMinutes: goalSleepMinutes, steps: goalSteps,
                    activeEnergyKcal: goalActiveEnergyKcal)
    }

    private var unitPreferences: UnitPreferences {
        UnitPreferences(distance: unitDistance, weight: unitWeight,
                        temperature: unitTemperature)
    }

    private var coverage: MetricCoverageSummary {
        MetricCoverage.summarize(
            catalog: HealthCatalog.all.map { (id: $0.id, name: $0.name) },
            recordedAtByID: health.readings.mapValues { $0.recordedAt },
            failedIDs: Set(health.failedMetricIDs),
            now: Date())
    }

    // Build 89 设置三期：提醒时段建议与数据保留自检，只陈述不自动改动。
    private var reminderSuggestion: SettingsDeepeningPhase3.ReminderSuggestion {
        SettingsDeepeningPhase3.reminderSuggestion(
            entries: journal.entries,
            preferences: notificationPreferences,
            now: Date())
    }

    private var retentionSelfCheck: SettingsDeepeningPhase3.RetentionSelfCheck {
        SettingsDeepeningPhase3.retentionSelfCheck(
            journalCount: journal.entries.count,
            oldestJournalAt: journal.entries.map(\.timestamp).min(),
            newestJournalAt: journal.entries.map(\.timestamp).max(),
            recordedMetricCount: coverage.recordedCount,
            readFailedMetricCount: coverage.readFailedCount,
            cleanableBytes: storageSummary.map { Int64($0.cleanableBytes) },
            lastRefreshedAt: health.lastRefreshedAt,
            now: Date())
    }

    // Build 94 设置四期：备份新鲜度趋势与授权覆盖趋势，只陈述不自动改动。
    private var backupFreshnessTrend: SettingsDeepeningPhase4.BackupFreshnessTrend {
        SettingsDeepeningPhase4.backupFreshnessTrend(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var authorizationCoverageTrend: SettingsDeepeningPhase4.AuthorizationCoverageTrend {
        SettingsDeepeningPhase4.authorizationCoverageTrend(
            coverage: coverage,
            lastRefreshedAt: health.lastRefreshedAt,
            now: Date())
    }

    // Build 99 设置五期：导出季节趋势与覆盖年龄分布，只陈述不自动改动。
    private var exportSeasonalTrend: SettingsDeepeningPhase5.ExportSeasonalTrend {
        SettingsDeepeningPhase5.exportSeasonalTrend(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageAgeDistribution: SettingsDeepeningPhase5.CoverageAgeDistribution {
        SettingsDeepeningPhase5.coverageAgeDistribution(
            coverage: coverage, now: Date())
    }

    // Build 104 设置六期：导出年龄分布与覆盖季节趋势，只陈述不自动改动。
    private var exportAgeDistribution: SettingsDeepeningPhase6.ExportAgeDistribution {
        SettingsDeepeningPhase6.exportAgeDistribution(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageSeasonalTrend: SettingsDeepeningPhase6.CoverageSeasonalTrend {
        SettingsDeepeningPhase6.coverageSeasonalTrend(
            coverage: coverage, now: Date())
    }

    // Build 109 设置七期：导出周历与覆盖周历，只陈述不自动改动。
    private var exportWeeklyCalendar: SettingsDeepeningPhase7.ExportWeeklyCalendar {
        SettingsDeepeningPhase7.exportWeeklyCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageWeeklyCalendar: SettingsDeepeningPhase7.CoverageWeeklyCalendar {
        SettingsDeepeningPhase7.coverageWeeklyCalendar(
            coverage: coverage, now: Date())
    }

    // Build 114 设置八期：导出月历与覆盖月历，只陈述不自动改动。
    private var exportMonthlyCalendar: SettingsDeepeningPhase8.ExportMonthlyCalendar {
        SettingsDeepeningPhase8.exportMonthlyCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageMonthlyCalendar: SettingsDeepeningPhase8.CoverageMonthlyCalendar {
        SettingsDeepeningPhase8.coverageMonthlyCalendar(
            coverage: coverage, now: Date())
    }

    // Build 119 设置九期：导出季度与覆盖季度，只陈述不自动改动。
    private var exportQuarterlyCalendar: SettingsDeepeningPhase9.ExportQuarterlyCalendar {
        SettingsDeepeningPhase9.exportQuarterlyCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageQuarterlyCalendar: SettingsDeepeningPhase9.CoverageQuarterlyCalendar {
        SettingsDeepeningPhase9.coverageQuarterlyCalendar(
            coverage: coverage, now: Date())
    }

    // Build 124 设置十期：导出年度与覆盖年度，只陈述不自动改动。
    private var exportAnnualCalendar: SettingsDeepeningPhase10.ExportAnnualCalendar {
        SettingsDeepeningPhase10.exportAnnualCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageAnnualCalendar: SettingsDeepeningPhase10.CoverageAnnualCalendar {
        SettingsDeepeningPhase10.coverageAnnualCalendar(
            coverage: coverage, now: Date())
    }

    // Build 129 设置十一期：导出时段与覆盖时段，只陈述不自动改动。
    private var exportDaypartCalendar: SettingsDeepeningPhase11.ExportDaypartCalendar {
        SettingsDeepeningPhase11.exportDaypartCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageDaypartCalendar: SettingsDeepeningPhase11.CoverageDaypartCalendar {
        SettingsDeepeningPhase11.coverageDaypartCalendar(
            coverage: coverage, now: Date())
    }

    // Build 134 设置十二期：导出/覆盖工作日周末，只陈述不自动改动。
    private var exportWeekdayWeekendCalendar: SettingsDeepeningPhase12.ExportWeekdayWeekendCalendar {
        SettingsDeepeningPhase12.exportWeekdayWeekendCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageWeekdayWeekendCalendar: SettingsDeepeningPhase12.CoverageWeekdayWeekendCalendar {
        SettingsDeepeningPhase12.coverageWeekdayWeekendCalendar(
            coverage: coverage, now: Date())
    }

    // Build 139 设置十三期：导出/覆盖星期几，只陈述不自动改动。
    private var exportWeekdayCalendar: SettingsDeepeningPhase13.ExportWeekdayCalendar {
        SettingsDeepeningPhase13.exportWeekdayCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageWeekdayCalendar: SettingsDeepeningPhase13.CoverageWeekdayCalendar {
        SettingsDeepeningPhase13.coverageWeekdayCalendar(
            coverage: coverage, now: Date())
    }

    // Build 144 设置十四期：导出/覆盖月份，只陈述不自动改动。
    private var exportMonthCalendar: SettingsDeepeningPhase14.ExportMonthCalendar {
        SettingsDeepeningPhase14.exportMonthCalendar(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageMonthCalendar: SettingsDeepeningPhase14.CoverageMonthCalendar {
        SettingsDeepeningPhase14.coverageMonthCalendar(
            coverage: coverage, now: Date())
    }

    // Build 149 设置十五期：导出/覆盖近30天对照，只陈述不自动改动。
    private var exportRolling30: SettingsDeepeningPhase15.ExportRolling30 {
        SettingsDeepeningPhase15.exportRolling30(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling30: SettingsDeepeningPhase15.CoverageRolling30 {
        SettingsDeepeningPhase15.coverageRolling30(
            coverage: coverage, now: Date())
    }

    // Build 154 设置十六期：导出/覆盖近7天对照，只陈述不自动改动。
    private var exportRolling7: SettingsDeepeningPhase16.ExportRolling7 {
        SettingsDeepeningPhase16.exportRolling7(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling7: SettingsDeepeningPhase16.CoverageRolling7 {
        SettingsDeepeningPhase16.coverageRolling7(
            coverage: coverage, now: Date())
    }

    // Build 159 设置十七期：导出/覆盖近14天对照，只陈述不自动改动。
    private var exportRolling14: SettingsDeepeningPhase17.ExportRolling14 {
        SettingsDeepeningPhase17.exportRolling14(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling14: SettingsDeepeningPhase17.CoverageRolling14 {
        SettingsDeepeningPhase17.coverageRolling14(
            coverage: coverage, now: Date())
    }

    // Build 164 设置十八期：导出/覆盖近21天对照，只陈述不自动改动。
    private var exportRolling21: SettingsDeepeningPhase18.ExportRolling21 {
        SettingsDeepeningPhase18.exportRolling21(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling21: SettingsDeepeningPhase18.CoverageRolling21 {
        SettingsDeepeningPhase18.coverageRolling21(
            coverage: coverage, now: Date())
    }

    // Build 169 设置十九期：导出/覆盖近28天对照，只陈述不自动改动。
    private var exportRolling28: SettingsDeepeningPhase19.ExportRolling28 {
        SettingsDeepeningPhase19.exportRolling28(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling28: SettingsDeepeningPhase19.CoverageRolling28 {
        SettingsDeepeningPhase19.coverageRolling28(
            coverage: coverage, now: Date())
    }

    // Build 174 设置二十期：导出/覆盖近35天对照，只陈述不自动改动。
    private var exportRolling35: SettingsDeepeningPhase20.ExportRolling35 {
        SettingsDeepeningPhase20.exportRolling35(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling35: SettingsDeepeningPhase20.CoverageRolling35 {
        SettingsDeepeningPhase20.coverageRolling35(
            coverage: coverage, now: Date())
    }

    // Build 179 设置二十一期：导出/覆盖近42天对照，只陈述不自动改动。
    private var exportRolling42: SettingsDeepeningPhase21.ExportRolling42 {
        SettingsDeepeningPhase21.exportRolling42(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling42: SettingsDeepeningPhase21.CoverageRolling42 {
        SettingsDeepeningPhase21.coverageRolling42(
            coverage: coverage, now: Date())
    }

    // Build 184 设置二十二期：导出/覆盖近49天对照，只陈述不自动改动。
    private var exportRolling49: SettingsDeepeningPhase22.ExportRolling49 {
        SettingsDeepeningPhase22.exportRolling49(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling49: SettingsDeepeningPhase22.CoverageRolling49 {
        SettingsDeepeningPhase22.coverageRolling49(
            coverage: coverage, now: Date())
    }

    // Build 189 设置二十三期：导出/覆盖近56天对照，只陈述不自动改动。
    private var exportRolling56: SettingsDeepeningPhase23.ExportRolling56 {
        SettingsDeepeningPhase23.exportRolling56(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling56: SettingsDeepeningPhase23.CoverageRolling56 {
        SettingsDeepeningPhase23.coverageRolling56(
            coverage: coverage, now: Date())
    }

    // Build 194 设置二十四期：导出/覆盖近63天对照，只陈述不自动改动。
    private var exportRolling63: SettingsDeepeningPhase24.ExportRolling63 {
        SettingsDeepeningPhase24.exportRolling63(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling63: SettingsDeepeningPhase24.CoverageRolling63 {
        SettingsDeepeningPhase24.coverageRolling63(
            coverage: coverage, now: Date())
    }

    // Build 199 设置二十五期：导出/覆盖近70天对照，只陈述不自动改动。
    private var exportRolling70: SettingsDeepeningPhase25.ExportRolling70 {
        SettingsDeepeningPhase25.exportRolling70(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling70: SettingsDeepeningPhase25.CoverageRolling70 {
        SettingsDeepeningPhase25.coverageRolling70(
            coverage: coverage, now: Date())
    }

    // Build 204 设置二十六期：导出/覆盖近77天对照，只陈述不自动改动。
    private var exportRolling77: SettingsDeepeningPhase26.ExportRolling77 {
        SettingsDeepeningPhase26.exportRolling77(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling77: SettingsDeepeningPhase26.CoverageRolling77 {
        SettingsDeepeningPhase26.coverageRolling77(
            coverage: coverage, now: Date())
    }

    // Build 209 设置二十七期：导出/覆盖近84天对照，只陈述不自动改动。
    private var exportRolling84: SettingsDeepeningPhase27.ExportRolling84 {
        SettingsDeepeningPhase27.exportRolling84(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling84: SettingsDeepeningPhase27.CoverageRolling84 {
        SettingsDeepeningPhase27.coverageRolling84(
            coverage: coverage, now: Date())
    }

    // Build 214 设置二十八期：导出/覆盖近91天对照，只陈述不自动改动。
    private var exportRolling91: SettingsDeepeningPhase28.ExportRolling91 {
        SettingsDeepeningPhase28.exportRolling91(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling91: SettingsDeepeningPhase28.CoverageRolling91 {
        SettingsDeepeningPhase28.coverageRolling91(
            coverage: coverage, now: Date())
    }

    // Build 219 设置二十九期：导出/覆盖近98天对照，只陈述不自动改动。
    private var exportRolling98: SettingsDeepeningPhase29.ExportRolling98 {
        SettingsDeepeningPhase29.exportRolling98(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling98: SettingsDeepeningPhase29.CoverageRolling98 {
        SettingsDeepeningPhase29.coverageRolling98(
            coverage: coverage, now: Date())
    }

    // Build 224 设置三十期：导出/覆盖近105天对照，只陈述不自动改动。
    private var exportRolling105: SettingsDeepeningPhase30.ExportRolling105 {
        SettingsDeepeningPhase30.exportRolling105(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling105: SettingsDeepeningPhase30.CoverageRolling105 {
        SettingsDeepeningPhase30.coverageRolling105(
            coverage: coverage, now: Date())
    }

    // Build 229 设置三十一期：导出/覆盖近112天对照，只陈述不自动改动。
    private var exportRolling112: SettingsDeepeningPhase31.ExportRolling112 {
        SettingsDeepeningPhase31.exportRolling112(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling112: SettingsDeepeningPhase31.CoverageRolling112 {
        SettingsDeepeningPhase31.coverageRolling112(
            coverage: coverage, now: Date())
    }

    // Build 234 设置三十二期：导出/覆盖近119天对照，只陈述不自动改动。
    private var exportRolling119: SettingsDeepeningPhase32.ExportRolling119 {
        SettingsDeepeningPhase32.exportRolling119(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling119: SettingsDeepeningPhase32.CoverageRolling119 {
        SettingsDeepeningPhase32.coverageRolling119(
            coverage: coverage, now: Date())
    }

    // Build 239 设置三十三期：导出/覆盖近126天对照，只陈述不自动改动。
    private var exportRolling126: SettingsDeepeningPhase33.ExportRolling126 {
        SettingsDeepeningPhase33.exportRolling126(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling126: SettingsDeepeningPhase33.CoverageRolling126 {
        SettingsDeepeningPhase33.coverageRolling126(
            coverage: coverage, now: Date())
    }

    // Build 244 设置三十四期：导出/覆盖近133天对照，只陈述不自动改动。
    private var exportRolling133: SettingsDeepeningPhase34.ExportRolling133 {
        SettingsDeepeningPhase34.exportRolling133(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling133: SettingsDeepeningPhase34.CoverageRolling133 {
        SettingsDeepeningPhase34.coverageRolling133(
            coverage: coverage, now: Date())
    }

    // Build 249 设置三十五期：导出/覆盖近140天对照，只陈述不自动改动。
    private var exportRolling140: SettingsDeepeningPhase35.ExportRolling140 {
        SettingsDeepeningPhase35.exportRolling140(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling140: SettingsDeepeningPhase35.CoverageRolling140 {
        SettingsDeepeningPhase35.coverageRolling140(
            coverage: coverage, now: Date())
    }

    // Build 254 设置三十六期：导出/覆盖近147天对照，只陈述不自动改动。
    private var exportRolling147: SettingsDeepeningPhase36.ExportRolling147 {
        SettingsDeepeningPhase36.exportRolling147(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling147: SettingsDeepeningPhase36.CoverageRolling147 {
        SettingsDeepeningPhase36.coverageRolling147(
            coverage: coverage, now: Date())
    }

    // Build 259 设置三十七期收尾：导出/覆盖近154天对照，只陈述不自动改动。
    private var exportRolling154: SettingsDeepeningPhase37.ExportRolling154 {
        SettingsDeepeningPhase37.exportRolling154(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling154: SettingsDeepeningPhase37.CoverageRolling154 {
        SettingsDeepeningPhase37.coverageRolling154(
            coverage: coverage, now: Date())
    }

    // Build 264 设置三十八期收尾：导出/覆盖近161天对照，只陈述不自动改动。
    private var exportRolling161: SettingsDeepeningPhase38.ExportRolling161 {
        SettingsDeepeningPhase38.exportRolling161(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling161: SettingsDeepeningPhase38.CoverageRolling161 {
        SettingsDeepeningPhase38.coverageRolling161(
            coverage: coverage, now: Date())
    }

    // Build 269 设置三十九期收尾：导出/覆盖近168天对照，只陈述不自动改动。
    private var exportRolling168: SettingsDeepeningPhase39.ExportRolling168 {
        SettingsDeepeningPhase39.exportRolling168(
            exportDates: ReportDeepeningPhase3
                .decodeExportRecords(exportHistoryJSON).map(\.date),
            now: Date())
    }

    private var coverageRolling168: SettingsDeepeningPhase39.CoverageRolling168 {
        SettingsDeepeningPhase39.coverageRolling168(
            coverage: coverage, now: Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 23) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(HealthTheme.teal).font(.title)
                            .accessibilityHidden(true)
                            .frame(width: 76, height: 76)
                            .background(HealthTheme.teal.opacity(0.24), in: RoundedRectangle(cornerRadius: 28))
                            .overlay {
                                RoundedRectangle(cornerRadius: 28)
                                    .stroke(HealthTheme.teal.opacity(0.38), lineWidth: 1)
                            }
                        VStack(alignment: .leading, spacing: 10) {
                            Text("你的健康数据，由你控制")
                                .font(.system(.title3, design: .rounded, weight: .bold)).tracking(-0.65)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("默认本机处理；把脉诊断报告按你授权回传自有 NAS，不含广告跟踪。")
                                .font(.footnote.weight(.medium)).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(26)
                    .background(
                        LinearGradient(
                            colors: [HealthTheme.teal.opacity(0.26),
                                     HealthTheme.teal.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 30))
                    .overlay {
                        RoundedRectangle(cornerRadius: 30)
                            .stroke(HealthTheme.teal.opacity(0.38), lineWidth: 1)
                    }
                    .shadow(color: HealthTheme.teal.opacity(0.28), radius: 22, y: 10)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 10, leading: 0, bottom: 16, trailing: 0))
                    .listRowSeparator(.hidden)
                    .accessibilityElement(children: .combine)
                }
                Section("外观") {
                    Picker("主题", selection: $themePreference) {
                        ForEach(AppThemePreference.allCases) { pref in
                            Text(pref.title).tag(pref)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityHint("选择浅色、深色或跟随系统外观")
                    Text("跟随系统会随 iPhone 的浅色/深色设置自动切换；切换主题不会重新加载数据或丢失当前页面。")
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                authorizationSection
                coverageSection
                notificationSection
                goalsSection
                unitsSection
                retentionSection
                phase3Section
                phase4Section
                phase5Section
                phase6Section
                phase7Section
                phase8Section
                phase9Section
                phase10Section
                phase11Section
                phase12Section
                phase13Section
                phase14Section
                phase15Section
                phase16Section
                phase17Section
                phase18Section
                phase19Section
                phase20Section
                phase21Section
                phase22Section
                phase23Section
                phase24Section
                phase25Section
                phase26Section
                phase27Section
                phase28Section
                phase29Section
                phase30Section
                phase31Section
                phase32Section
                phase33Section
                phase34Section
                phase35Section
                phase36Section
                phase37Section
                phase38Section
                phase39Section
                Section("实验功能") {
                    NavigationLink {
                        PPGCaptureView()
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "waveform.path.ecg")
                                .foregroundStyle(HealthTheme.teal)
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .accessibilityHidden(true)
                            Text("指尖脉搏信号采集")
                        }
                    }
                }
                storageSection
                Section("我的健康档案") {
                    LabeledContent("健康日志", value: "\(journal.entries.count) 条")
                    Button("清空 App 内全部健康日志", role: .destructive) { showDeleteConfirmation = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .disabled(journal.entries.isEmpty)
                    Text("清理只影响本应用私有日志，不会删除 Apple 健康中的测量数据。")
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                Section("隐私与安全") {
                    HStack(spacing: 16) {
                        Image(systemName: "network.slash")
                            .foregroundStyle(HealthTheme.teal)
                            .frame(width: 42, height: 42)
                            .background(HealthTheme.teal.opacity(0.22),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .accessibilityHidden(true)
                        Text("健康指标按需访问，不连接第三方服务器")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 16) {
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                            .foregroundStyle(HealthTheme.teal)
                            .frame(width: 42, height: 42)
                            .background(HealthTheme.teal.opacity(0.22),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .accessibilityHidden(true)
                        Text("日志写入 App 私有目录并启用文件保护")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 16) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(HealthTheme.teal)
                            .frame(width: 42, height: 42)
                            .background(HealthTheme.teal.opacity(0.22),
                                        in: RoundedRectangle(cornerRadius: 15))
                            .accessibilityHidden(true)
                        Text("PDF 仅在主动生成后交由系统分享")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("手表版采用独立 HealthKit 授权；从手表向手机只传递刷新时间，不传输原始医疗读数。")
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                Section("Apple Watch 配套安装") {
                    Text("必须为 watchOS Target 提供正确的 Bundle ID、手表 UDID 和描述文件。你现有的第三方 P12 不保证包含 Watch 安装权限。")
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                Section("关于") {
                    LabeledContent("产品", value: "健康中枢 · Health Intelligence")
                    LabeledContent("版本", value: versionText)
                    NavigationLink {
                        UpdateCenterView()
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "arrow.down.circle")
                                .foregroundStyle(HealthTheme.teal)
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .accessibilityHidden(true)
                            Text("检查更新")
                        }
                    }
                    .accessibilityIdentifier("update-center-entry")
                    NavigationLink {
                        VersionHistoryView(currentBuild: currentBuildNumber)
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: "clock.arrow.circlepath")
                                .foregroundStyle(HealthTheme.teal)
                                .frame(width: 42, height: 42)
                                .background(HealthTheme.teal.opacity(0.22),
                                            in: RoundedRectangle(cornerRadius: 15))
                                .accessibilityHidden(true)
                            Text("版本历史")
                        }
                    }
                    .accessibilityIdentifier("settings-version-history-entry")
                    LabeledContent("健康数据", value: "HealthKit")
                    Text("非医疗器械，不用于疾病诊断或急救监护。")
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(HealthTheme.canvas.ignoresSafeArea())
            .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
            .listSectionSpacing(30)
            .listRowSeparatorTint(HealthTheme.muted.opacity(0.06))
            .environment(\.defaultMinListRowHeight, 62)
            .lineSpacing(8)
            .monospacedDigit()
            .tint(HealthTheme.teal)
            .navigationTitle("设置与隐私")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
            .confirmationDialog("确定清空本机日志？", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
                Button("永久清空本机健康日志", role: .destructive) { journal.removeAll() }
            } message: {
                Text("此操作不可撤销，不影响 Apple 健康的数据。")
            }
            .confirmationDialog("清理临时文件？", isPresented: $showCleanConfirmation, titleVisibility: .visible) {
                Button("清理临时文件", role: .destructive) { cleanTemporaryFiles() }
            } message: {
                Text("只删除导出的报告、备份文件与下载的安装包等临时产物，需要时可重新生成或下载；健康日志、把脉档案等你的数据不会被删除。")
            }
            .task { refreshLocalState() }
            .onChange(of: scenePhase) { _, phase in
                // 从系统设置改完权限回来，立即刷新自检结论。
                if phase == .active { refreshLocalState() }
            }
        }
    }

    // MARK: - 通知偏好（本地）

    @ViewBuilder
    private var notificationSection: some View {
        Section("通知偏好") {
            Toggle("把脉复测提醒", isOn: $notifyPulseReminder)
            Toggle("周报提醒", isOn: $notifyWeeklyReport)
            Toggle("版本更新提醒", isOn: $notifyUpdate)
            Stepper("安静时段开始：\(notifyQuietStartHour):00",
                    value: $notifyQuietStartHour, in: 0...23)
            Stepper("安静时段结束：\(notifyQuietEndHour):00",
                    value: $notifyQuietEndHour, in: 0...23)
            Text(notificationPreferences.summaryText)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-notification-summary")
        }
    }

    // MARK: - 目标自定义（本地）

    @ViewBuilder
    private var goalsSection: some View {
        Section("每日目标") {
            Stepper("睡眠目标：\(customGoals.sleepText)",
                    value: $goalSleepMinutes,
                    in: CustomGoals.sleepRange, step: 15)
            Stepper("步数目标：\(goalSteps) 步",
                    value: $goalSteps,
                    in: CustomGoals.stepsRange, step: 500)
            Stepper("活动能量目标：\(goalActiveEnergyKcal) 千卡",
                    value: $goalActiveEnergyKcal,
                    in: CustomGoals.energyRange, step: 50)
            if !customGoals.isDefault {
                Button("恢复默认目标") {
                    goalSleepMinutes = CustomGoals.defaultSleepMinutes
                    goalSteps = CustomGoals.defaultSteps
                    goalActiveEnergyKcal = CustomGoals.defaultActiveEnergyKcal
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("settings-goals-reset")
            }
            Text(customGoals.summaryText)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-goals-summary")
        }
    }

    // MARK: - 单位偏好（本地）

    @ViewBuilder
    private var unitsSection: some View {
        Section("单位偏好") {
            Picker("距离", selection: $unitDistance) {
                ForEach(DistanceUnit.allCases, id: \.self) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            Picker("体重", selection: $unitWeight) {
                ForEach(WeightUnit.allCases, id: \.self) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            Picker("温度", selection: $unitTemperature) {
                ForEach(TemperatureUnit.allCases, id: \.self) { unit in
                    Text(unit.title).tag(unit)
                }
            }
            Text(unitPreferences.previewText)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-units-preview")
            Text(unitPreferences.summaryText)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-units-summary")
        }
    }

    // MARK: - 数据保留策略

    @ViewBuilder
    private var retentionSection: some View {
        Section("数据保留策略") {
            Text(DataRetentionPolicy.summaryText)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-retention-summary")
            ForEach(DataRetentionPolicy.rows, id: \.title) { row in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(row.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Spacer()
                        Text(row.retention)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.teal)
                            .multilineTextAlignment(.trailing)
                    }
                    Text(row.detail)
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - 提醒建议与保留自检（设置三期）

    @ViewBuilder
    private var phase3Section: some View {
        Section("提醒时段建议") {
            Text(reminderSuggestion.detailLine)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-reminder-suggestion")
        }
        Section("数据保留自检") {
            Text(retentionSelfCheck.summaryText)
                .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings-retention-self-check-summary")
            ForEach(retentionSelfCheck.rows, id: \.title) { row in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 13) {
                        Image(systemName: row.needsAttention
                              ? "exclamationmark.triangle.fill"
                              : "checkmark.circle.fill")
                            .foregroundStyle(row.needsAttention
                                             ? HealthTheme.amber : HealthTheme.teal)
                            .frame(width: 44, height: 44)
                            .background(
                                (row.needsAttention
                                 ? HealthTheme.amber : HealthTheme.teal).opacity(0.20),
                                in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke((row.needsAttention
                                             ? HealthTheme.amber
                                             : HealthTheme.teal).opacity(0.31),
                                            lineWidth: 1)
                            }
                            .accessibilityHidden(true)
                        Text(row.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Spacer()
                        Text(row.statusText)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.muted)
                            .multilineTextAlignment(.trailing)
                    }
                    Text(row.detail)
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: - 备份新鲜度与授权覆盖趋势（设置四期）

    @ViewBuilder
    private var phase4Section: some View {
        Section("备份新鲜度趋势") {
            Text(backupFreshnessTrend.detailLine)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-backup-freshness-trend")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("授权覆盖趋势") {
            Text(authorizationCoverageTrend.detailLine)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-authorization-coverage-trend")
        }
    }

    // MARK: - 导出季节趋势与覆盖年龄分布（设置五期）

    @ViewBuilder
    private var phase5Section: some View {
        Section("导出季节趋势") {
            ForEach(Array(exportSeasonalTrend.seasons.reversed().enumerated()),
                    id: \.offset) { _, season in
                Text(season.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportSeasonalTrend.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-seasonal-trend")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖年龄分布") {
            Text(coverageAgeDistribution.detailLine)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-coverage-age-distribution")
            ForEach(Array(coverageAgeDistribution.rows.prefix(8).enumerated()),
                    id: \.offset) { _, row in
                Text(row.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
    }

    // MARK: - 导出年龄分布与覆盖季节趋势（设置六期）

    @ViewBuilder
    private var phase6Section: some View {
        Section("导出年龄分布") {
            Text(exportAgeDistribution.detailLine)
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                .accessibilityIdentifier("settings-export-age-distribution")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖季节趋势") {
            ForEach(Array(coverageSeasonalTrend.seasons.reversed().enumerated()),
                    id: \.offset) { _, season in
                Text(season.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageSeasonalTrend.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-seasonal-trend")
        }
    }

    // MARK: - 导出周历与覆盖周历（设置七期）

    @ViewBuilder
    private var phase7Section: some View {
        Section("导出周历") {
            ForEach(Array(exportWeeklyCalendar.weeks.reversed().enumerated()),
                    id: \.offset) { _, week in
                Text(week.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportWeeklyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-weekly-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖周历") {
            ForEach(Array(coverageWeeklyCalendar.weeks.reversed().enumerated()),
                    id: \.offset) { _, week in
                Text(week.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageWeeklyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-weekly-calendar")
        }
    }


    // MARK: - 导出月历与覆盖月历（设置八期）

    @ViewBuilder
    private var phase8Section: some View {
        Section("导出月历") {
            ForEach(Array(exportMonthlyCalendar.months.reversed().enumerated()),
                    id: \.offset) { _, month in
                Text(month.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportMonthlyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-monthly-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖月历") {
            ForEach(Array(coverageMonthlyCalendar.months.reversed().enumerated()),
                    id: \.offset) { _, month in
                Text(month.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageMonthlyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-monthly-calendar")
        }
    }

    // MARK: - 导出季度与覆盖季度（设置九期）

    @ViewBuilder
    private var phase9Section: some View {
        Section("导出季度") {
            ForEach(Array(exportQuarterlyCalendar.quarters.reversed().enumerated()),
                    id: \.offset) { _, quarter in
                Text(quarter.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportQuarterlyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-quarterly-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖季度") {
            ForEach(Array(coverageQuarterlyCalendar.quarters.reversed().enumerated()),
                    id: \.offset) { _, quarter in
                Text(quarter.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageQuarterlyCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-quarterly-calendar")
        }
    }

    // MARK: - 导出年度与覆盖年度（设置十期）

    @ViewBuilder
    private var phase10Section: some View {
        Section("导出年度") {
            ForEach(Array(exportAnnualCalendar.years.reversed().enumerated()),
                    id: \.offset) { _, year in
                Text(year.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportAnnualCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-annual-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖年度") {
            ForEach(Array(coverageAnnualCalendar.years.reversed().enumerated()),
                    id: \.offset) { _, year in
                Text(year.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageAnnualCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-annual-calendar")
        }
    }

    // MARK: - 导出时段与覆盖时段（设置十一期）

    @ViewBuilder
    private var phase11Section: some View {
        Section("导出时段") {
            ForEach(exportDaypartCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportDaypartCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-daypart-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖时段") {
            ForEach(coverageDaypartCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageDaypartCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-daypart-calendar")
        }
    }

    // MARK: - 导出与覆盖工作日周末（设置十二期）

    @ViewBuilder
    private var phase12Section: some View {
        Section("导出工作日周末") {
            ForEach(exportWeekdayWeekendCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportWeekdayWeekendCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-weekday-weekend-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖工作日周末") {
            ForEach(coverageWeekdayWeekendCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageWeekdayWeekendCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-weekday-weekend-calendar")
        }
    }

    // MARK: - 导出与覆盖星期几（设置十三期）

    @ViewBuilder
    private var phase13Section: some View {
        Section("导出星期几") {
            ForEach(exportWeekdayCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportWeekdayCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-weekday-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖星期几") {
            ForEach(coverageWeekdayCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageWeekdayCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-weekday-calendar")
        }
    }

    // MARK: - 导出与覆盖月份（设置十四期）

    @ViewBuilder
    private var phase14Section: some View {
        Section("导出月份") {
            ForEach(exportMonthCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportMonthCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-month-calendar")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖月份") {
            ForEach(coverageMonthCalendar.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageMonthCalendar.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-month-calendar")
        }
    }

    // MARK: - 导出与覆盖近30天对照（设置十五期）

    @ViewBuilder
    private var phase15Section: some View {
        Section("导出近30天对照") {
            ForEach(exportRolling30.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling30.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling30")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近30天对照") {
            ForEach(coverageRolling30.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling30.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling30")
        }
    }

    // MARK: - 导出与覆盖近7天对照（设置十六期）

    @ViewBuilder
    private var phase16Section: some View {
        Section("导出近7天对照") {
            ForEach(exportRolling7.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling7.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling7")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近7天对照") {
            ForEach(coverageRolling7.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling7.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling7")
        }
    }

    // MARK: - 导出与覆盖近14天对照（设置十七期）

    @ViewBuilder
    private var phase17Section: some View {
        Section("导出近14天对照") {
            ForEach(exportRolling14.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling14.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling14")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近14天对照") {
            ForEach(coverageRolling14.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling14.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling14")
        }
    }

    // MARK: - 导出与覆盖近21天对照（设置十八期）

    @ViewBuilder
    private var phase18Section: some View {
        Section("导出近21天对照") {
            ForEach(exportRolling21.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling21.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling21")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近21天对照") {
            ForEach(coverageRolling21.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling21.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling21")
        }
    }

    // MARK: - 导出与覆盖近28天对照（设置十九期）

    @ViewBuilder
    private var phase19Section: some View {
        Section("导出近28天对照") {
            ForEach(exportRolling28.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling28.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling28")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近28天对照") {
            ForEach(coverageRolling28.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling28.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling28")
        }
    }


    // MARK: - 导出与覆盖近35天对照（设置二十期）

    @ViewBuilder
    private var phase20Section: some View {
        Section("导出近35天对照") {
            ForEach(exportRolling35.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling35.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling35")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近35天对照") {
            ForEach(coverageRolling35.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling35.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling35")
        }
    }


    // MARK: - 导出与覆盖近42天对照（设置二十一期）

    @ViewBuilder
    private var phase21Section: some View {
        Section("导出近42天对照") {
            ForEach(exportRolling42.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling42.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling42")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近42天对照") {
            ForEach(coverageRolling42.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling42.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling42")
        }
    }

    // MARK: - 导出与覆盖近49天对照（设置二十二期）

    @ViewBuilder
    private var phase22Section: some View {
        Section("导出近49天对照") {
            ForEach(exportRolling49.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling49.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling49")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近49天对照") {
            ForEach(coverageRolling49.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling49.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling49")
        }
    }

    // MARK: - 导出与覆盖近56天对照（设置二十三期）

    @ViewBuilder
    private var phase23Section: some View {
        Section("导出近56天对照") {
            ForEach(exportRolling56.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling56.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling56")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近56天对照") {
            ForEach(coverageRolling56.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling56.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling56")
        }
    }

    // MARK: - 导出与覆盖近63天对照（设置二十四期）

    @ViewBuilder
    private var phase24Section: some View {
        Section("导出近63天对照") {
            ForEach(exportRolling63.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling63.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling63")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近63天对照") {
            ForEach(coverageRolling63.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling63.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling63")
        }
    }

    // MARK: - 导出与覆盖近70天对照（设置二十五期）

    @ViewBuilder
    private var phase25Section: some View {
        Section("导出近70天对照") {
            ForEach(exportRolling70.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling70.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling70")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近70天对照") {
            ForEach(coverageRolling70.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling70.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling70")
        }
    }


    // MARK: - 导出与覆盖近77天对照（设置二十六期）

    @ViewBuilder
    private var phase26Section: some View {
        Section("导出近77天对照") {
            ForEach(exportRolling77.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling77.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling77")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近77天对照") {
            ForEach(coverageRolling77.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling77.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling77")
        }
    }

    // MARK: - 导出与覆盖近84天对照（设置二十七期）

    @ViewBuilder
    private var phase27Section: some View {
        Section("导出近84天对照") {
            ForEach(exportRolling84.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling84.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling84")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近84天对照") {
            ForEach(coverageRolling84.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling84.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling84")
        }
    }

    // MARK: - 导出与覆盖近91天对照（设置二十八期）

    @ViewBuilder
    private var phase28Section: some View {
        Section("导出近91天对照") {
            ForEach(exportRolling91.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling91.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling91")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近91天对照") {
            ForEach(coverageRolling91.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling91.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling91")
        }
    }

    // MARK: - 导出与覆盖近98天对照（设置二十九期）

    @ViewBuilder
    private var phase29Section: some View {
        Section("导出近98天对照") {
            ForEach(exportRolling98.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling98.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling98")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近98天对照") {
            ForEach(coverageRolling98.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling98.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling98")
        }
    }

    // MARK: - 导出与覆盖近105天对照（设置三十期）

    @ViewBuilder
    private var phase30Section: some View {
        Section("导出近105天对照") {
            ForEach(exportRolling105.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling105.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling105")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近105天对照") {
            ForEach(coverageRolling105.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling105.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling105")
        }
    }

    // MARK: - 导出与覆盖近112天对照（设置三十一期）

    @ViewBuilder
    private var phase31Section: some View {
        Section("导出近112天对照") {
            ForEach(exportRolling112.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling112.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling112")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近112天对照") {
            ForEach(coverageRolling112.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling112.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling112")
        }
    }


    // MARK: - 导出与覆盖近119天对照（设置三十二期）

    @ViewBuilder
    private var phase32Section: some View {
        Section("导出近119天对照") {
            ForEach(exportRolling119.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling119.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling119")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近119天对照") {
            ForEach(coverageRolling119.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling119.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling119")
        }
    }

    // MARK: - 导出与覆盖近126天对照（设置三十三期）

    @ViewBuilder
    private var phase33Section: some View {
        Section("导出近126天对照") {
            ForEach(exportRolling126.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling126.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling126")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近126天对照") {
            ForEach(coverageRolling126.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling126.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling126")
        }
    }

    // MARK: - 导出与覆盖近133天对照（设置三十四期）

    @ViewBuilder
    private var phase34Section: some View {
        Section("导出近133天对照") {
            ForEach(exportRolling133.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling133.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling133")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近133天对照") {
            ForEach(coverageRolling133.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling133.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling133")
        }
    }

    // MARK: - 导出与覆盖近140天对照（设置三十五期）

    @ViewBuilder
    private var phase35Section: some View {
        Section("导出近140天对照") {
            ForEach(exportRolling140.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling140.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.3).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling140")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近140天对照") {
            ForEach(coverageRolling140.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling140.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.3).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling140")
        }
    }


    // MARK: - 导出与覆盖近147天对照（设置三十六期）

    @ViewBuilder
    private var phase36Section: some View {
        Section("导出近147天对照") {
            ForEach(exportRolling147.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling147.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling147")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近147天对照") {
            ForEach(coverageRolling147.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling147.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling147")
        }
    }

    // MARK: - 导出与覆盖近154天对照（设置三十七期收尾）

    @ViewBuilder
    private var phase37Section: some View {
        Section("导出近154天对照") {
            ForEach(exportRolling154.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling154.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling154")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近154天对照") {
            ForEach(coverageRolling154.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling154.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling154")
        }
    }
    // MARK: - 导出与覆盖近161天对照（设置三十八期收尾）

    @ViewBuilder
    private var phase38Section: some View {
        Section("导出近161天对照") {
            ForEach(exportRolling161.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling161.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling161")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近161天对照") {
            ForEach(coverageRolling161.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling161.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling161")
        }
    }
    // MARK: - 导出与覆盖近168天对照（设置三十九期收尾）

    @ViewBuilder
    private var phase39Section: some View {
        Section("导出近168天对照") {
            ForEach(exportRolling168.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(exportRolling168.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-export-rolling168")
            if !exportHistoryJSON.isEmpty
                && ReportDeepeningPhase3.decodeExportRecords(exportHistoryJSON).isEmpty {
                Text("本机导出历史记录读不出来，可能已损坏；读不出来不等于没导出过。")
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
        }
        Section("覆盖近168天对照") {
            ForEach(coverageRolling168.segments) { segment in
                Text(segment.lineText)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
            }
            Text(coverageRolling168.summaryLine)
                .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.4).foregroundStyle(.primary)
                .accessibilityIdentifier("settings-coverage-rolling168")
        }
    }


    // MARK: - 授权自检

    @ViewBuilder
    private var authorizationSection: some View {
        Section("授权状态自检") {
            ForEach(
                Array(AuthorizationSelfCheck.rows(
                    healthState: health.accessState,
                    cameraStatus: cameraStatus).enumerated()),
                id: \.offset
            ) { _, row in
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 13) {
                        Image(systemName: row.needsAttention
                              ? "exclamationmark.triangle.fill"
                              : "checkmark.circle.fill")
                            .foregroundStyle(row.needsAttention
                                             ? HealthTheme.amber : HealthTheme.teal)
                            .frame(width: 44, height: 44)
                            .background(
                                (row.needsAttention
                                 ? HealthTheme.amber : HealthTheme.teal).opacity(0.20),
                                in: RoundedRectangle(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke((row.needsAttention
                                             ? HealthTheme.amber
                                             : HealthTheme.teal).opacity(0.31),
                                            lineWidth: 1)
                            }
                            .accessibilityHidden(true)
                        Text(row.title).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                        Spacer()
                        Text(row.statusText)
                            .font(.system(.subheadline, design: .rounded, weight: .semibold)).tracking(-0.25)
                            .foregroundStyle(HealthTheme.muted)
                            .multilineTextAlignment(.trailing)
                    }
                    Text(row.detail)
                        .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                    authorizationActionButton(row.action)
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
            Button("重新读取健康记录") { Task { await health.refresh() } }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(health.isLoading)
                .accessibilityIdentifier("settings-refresh-health")
            Text("出于隐私保护，HealthKit 不允许第三方 App 精确判断读取权限是否被拒绝；没有记录不等于测量正常。")
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
        }
    }

    @ViewBuilder
    private func authorizationActionButton(
        _ action: AuthorizationCheckRow.Action
    ) -> some View {
        switch action {
        case .requestHealthAccess:
            Button("授权或调整健康访问") { Task { await health.connectAndRefresh() } }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(health.isLoading || !health.isHealthAvailable)
                .accessibilityIdentifier("settings-request-health-access")
        case .openSystemSettings:
            Button("打开系统设置") { openSystemSettings() }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .accessibilityIdentifier("settings-open-system-settings")
        case .none:
            EmptyView()
        }
    }

    // MARK: - 数据覆盖一览

    @ViewBuilder
    private var coverageSection: some View {
        Section("数据覆盖一览") {
            Text(coverage.summaryText)
                .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("settings-coverage-summary")
            if let freshest = coverage.freshestRecordedAt {
                LabeledContent("最近一条记录", value: ChineseDateTime.full(freshest))
            } else {
                LabeledContent("最近一条记录", value: "暂无")
            }
            if let refreshed = health.lastRefreshedAt {
                LabeledContent("上次成功刷新", value: ChineseDateTime.full(refreshed))
            } else {
                LabeledContent("上次成功刷新", value: "尚未刷新")
            }
            NavigationLink {
                MetricCoverageListView(summary: coverage)
            } label: {
                HStack(spacing: 16) {
                    Image(systemName: "list.bullet.rectangle")
                        .foregroundStyle(HealthTheme.teal)
                        .frame(width: 42, height: 42)
                        .background(HealthTheme.teal.opacity(0.22),
                                    in: RoundedRectangle(cornerRadius: 15))
                        .accessibilityHidden(true)
                    Text("逐项查看覆盖情况")
                }
            }
            .accessibilityIdentifier("settings-coverage-detail-entry")
            Text("「暂无记录」可能是手表未产生该项数据，也可能是未授权读取，系统不允许 App 区分；「读取失败」是本轮查询出错，与无记录不是一回事。")
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
        }
    }

    // MARK: - 存储占用与清理

    @ViewBuilder
    private var storageSection: some View {
        Section("本机存储") {
            if let summary = storageSummary {
                ForEach(summary.entries, id: \.name) { entry in
                    LabeledContent(entry.name, value: entry.sizeText)
                }
                LabeledContent("合计", value: summary.totalText)
                    .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                Button("清理临时文件（\(summary.cleanableText)）", role: .destructive) {
                    showCleanConfirmation = true
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(summary.cleanableBytes == 0)
                .accessibilityIdentifier("settings-clean-temporary")
            } else {
                HStack(spacing: 13) {
                    ProgressView()
                    Text("正在盘点本机存储…")
                        .font(.subheadline.weight(.medium)).tracking(-0.2).foregroundStyle(HealthTheme.muted)
                }
            }
            if let cleanupMessage {
                Text(cleanupMessage)
                    .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                    .accessibilityIdentifier("settings-cleanup-result")
            }
            Text("清理只删除导出的报告、备份与下载安装包等临时产物；健康日志、把脉档案等数据不在清理范围内。")
                .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
        }
    }

    // MARK: - 本地状态

    private func refreshLocalState() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: cameraStatus = .authorized
        case .denied: cameraStatus = .denied
        case .restricted: cameraStatus = .restricted
        case .notDetermined: cameraStatus = .notDetermined
        @unknown default: cameraStatus = .notDetermined
        }
        Task.detached(priority: .utility) {
            let summary = AppStorageInspector.scan()
            await MainActor.run { storageSummary = summary }
        }
    }

    private func cleanTemporaryFiles() {
        Task.detached(priority: .utility) {
            let result = AppStorageInspector.cleanTemporaryArtifacts()
            let summary = AppStorageInspector.scan()
            await MainActor.run {
                storageSummary = summary
                if result.failedCount > 0 {
                    cleanupMessage = "已清理 \(result.removedCount) 个临时文件，释放 \(StorageSizeText.format(result.freedBytes))；\(result.failedCount) 个未能删除，可稍后再试。"
                } else if result.removedCount > 0 {
                    cleanupMessage = "已清理 \(result.removedCount) 个临时文件，释放 \(StorageSizeText.format(result.freedBytes))。"
                } else {
                    cleanupMessage = "没有可清理的临时文件。"
                }
            }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

/// 逐项覆盖清单：每项指标的状态与最近记录时间，不显示数值，
/// 避免设置页变成第二个数据页；数值仍在各指标页看。
private struct MetricCoverageListView: View {
    let summary: MetricCoverageSummary

    var body: some View {
        List {
            Section {
                Text(summary.summaryText)
                    .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Section("逐项状态") {
                ForEach(summary.entries, id: \.metricID) { entry in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(entry.name).font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                            Spacer()
                            Text(entry.status.title)
                                .font(.caption.weight(.semibold)).tracking(-0.1)
                                .foregroundStyle(color(for: entry.status))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(color(for: entry.status).opacity(0.22),
                                            in: Capsule())
                        }
                        if let recordedAt = entry.recordedAt {
                            Text("最近记录：\(ChineseDateTime.full(recordedAt))")
                                .font(.caption.weight(.medium)).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(HealthTheme.canvas.ignoresSafeArea())
        .listSectionSpacing(30)
        .listRowSeparatorTint(HealthTheme.muted.opacity(0.06))
        .environment(\.defaultMinListRowHeight, 62)
        .lineSpacing(8)
        .monospacedDigit()
        .tint(HealthTheme.teal)
        .navigationTitle("数据覆盖")
    }

    private func color(for status: MetricCoverageStatus) -> Color {
        switch status {
        case .readFailed: return HealthTheme.coral
        case .noRecord: return HealthTheme.muted
        case .recorded: return HealthTheme.teal
        }
    }
}

/// 关于页版本历史：只记已交付构建，当前构建标记；更新的构建如实说明。
private struct VersionHistoryView: View {
    let currentBuild: Int?

    var body: some View {
        List {
            Section {
                Text(VersionHistory.currentText(build: currentBuild))
                    .font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-version-history-current")
            }
            Section("已交付版本") {
                ForEach(VersionHistory.entries, id: \.build) { entry in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 13) {
                            Text("Build \(entry.build)").font(.system(.headline, design: .rounded, weight: .bold)).tracking(-0.35)
                            if entry.build == currentBuild {
                                Text("当前")
                                    .font(.caption.weight(.semibold)).tracking(-0.1)
                                    .foregroundStyle(HealthTheme.teal)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(HealthTheme.teal.opacity(0.24),
                                                in: Capsule())
                            }
                        }
                        Text(entry.highlights)
                            .font(.footnote).tracking(-0.1).foregroundStyle(HealthTheme.muted)
                    }
                    .padding(.vertical, 9)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(HealthTheme.canvas.ignoresSafeArea())
        .listSectionSpacing(30)
        .listRowSeparatorTint(HealthTheme.muted.opacity(0.06))
        .environment(\.defaultMinListRowHeight, 62)
        .lineSpacing(8)
        .monospacedDigit()
        .tint(HealthTheme.teal)
        .navigationTitle("版本历史")
    }
}
