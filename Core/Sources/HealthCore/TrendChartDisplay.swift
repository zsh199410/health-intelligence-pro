import Foundation

/// Display model for a daily trend chart: gap-free runs, the window actually
/// shown, and whether the shown data is stale from a failed reload.
/// The page feeds it the raw loaded points plus the load state recorded by
/// `HealthViewModel.loadTrend`; it owns no fetching and no HealthKit access,
/// so the missing-day / future-sample / window-switching behaviour is
/// unit-testable here with synthetic points. `MetricDetailView` derives the
/// same values inline; this type is the shared derivation for pages that
/// cannot reuse that view.
public struct TrendChartDisplay {
    /// Gap-free runs of daily points, oldest first. Each run's points carry
    /// the calendar day as `recordedAt`; a run with one point is still a
    /// run, shown as a single dot, never bridged to its neighbours.
    public let runs: [[TrendPoint]]
    /// The window the points on screen were actually loaded for. A failed
    /// reload keeps the previous window's view instead of presenting it as
    /// the newly requested window.
    public let displayedDays: Int
    /// True only when this load failed while older points are still held.
    public let isStale: Bool

    public var points: [TrendPoint] { runs.flatMap { $0 } }
    public var lastDate: Date? { points.map(\.recordedAt).max() }

    public init(points: [TrendPoint], selectedDays: Int, loadedWindowDays: Int?,
                loadFailed: Bool, end: Date = Date(), calendar: Calendar = .current) {
        let hasOldPoints = !points.isEmpty
        isStale = loadFailed && hasOldPoints
        if isStale, let oldDays = loadedWindowDays {
            displayedDays = oldDays
        } else {
            displayedDays = selectedDays
        }
        let profile = DailyTrendProfile(points: points, end: end, calendar: calendar)
        runs = profile.runs(days: displayedDays)
    }
}
