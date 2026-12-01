import Foundation

/// Tracks in-flight trend-load generations per metric, so a response that
/// arrives after its request was superseded — the user switched windows,
/// or another page started a newer request for the same metric — is
/// discarded instead of overwriting the current window's data.
///
/// Build 31 (GPT 7301487284): the generation guard previously lived inline
/// in `HealthViewModel.loadTrend` and could not be unit-tested. The guard
/// itself is pure logic and now lives here; the view model only calls it.
/// `TrendChartDisplay` then derives what the screen actually shows from
/// the surviving load state.
public struct TrendLoadGuard {
    private var generations: [String: Int] = [:]

    public init() {}

    /// Start a load for `id`. Returns the generation the caller must
    /// present when its response arrives.
    public mutating func begin(id: String) -> Int {
        let generation = (generations[id] ?? 0) + 1
        generations[id] = generation
        return generation
    }

    /// True only when `generation` is still the latest begun for `id`.
    public func isCurrent(id: String, generation: Int) -> Bool {
        generations[id] == generation
    }
}
