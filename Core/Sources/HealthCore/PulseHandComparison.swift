import Foundation

/// Descriptive independent comparisons; deliberately no clinical thresholds.
public enum PulseHandComparison {
    public static func absoluteDifference(left: PulseMeasurementSession.Optical,
                                          right: PulseMeasurementSession.Optical) -> Double? {
        guard left.hand == .left, right.hand == .right, left.hasValidMetadata, right.hasValidMetadata,
              left.end <= right.start || right.end <= left.start,
              abs(left.start.timeIntervalSince(right.start)) <= 600,
              abs(left.end.timeIntervalSince(left.start) - right.end.timeIntervalSince(right.start)) <= 2 else { return nil }
        return abs(left.rate - right.rate)
    }
}
