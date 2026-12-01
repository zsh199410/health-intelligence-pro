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
    /// True while a load for the requested window is in flight.
    public let isLoading: Bool
    /// The window actually requested by the page.
    public let selectedDays: Int
    /// True when the points on screen belong to a different window than the
    /// one requested (a new range is loading, or a failed reload kept the
    /// old window). The view labels this explicitly instead of presenting
    /// old-window data as the new window.
    public var isWindowMismatched: Bool { displayedDays != selectedDays }

    public var points: [TrendPoint] { runs.flatMap { $0 } }
    public var lastDate: Date? { points.map(\.recordedAt).max() }

    public init(points: [TrendPoint], selectedDays: Int, loadedWindowDays: Int?,
                loadFailed: Bool, isLoading: Bool = false, end: Date = Date(), calendar: Calendar = .current) {
        let hasOldPoints = !points.isEmpty
        isStale = loadFailed && hasOldPoints
        self.isLoading = isLoading
        self.selectedDays = selectedDays
        // Build 30 fix: while a new range is loading, the points on screen
        // still belong to the previously loaded window, so the displayed
        // window is that window, not the requested one. (The first version
        // only pinned the window on failure, so a loading switch mislabelled
        // old-window points as the new window -- the #309 core-tests failure.)
        if (isStale || isLoading), let oldDays = loadedWindowDays {
            displayedDays = oldDays
        } else {
            displayedDays = selectedDays
        }
        let profile = DailyTrendProfile(points: points, end: end, calendar: calendar)
        runs = profile.runs(days: displayedDays)
    }
}
