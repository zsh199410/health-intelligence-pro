import Foundation

/// Descriptive features of the estimator's accepted contiguous interval segment.
/// These are optical intervals, not clinical HRV, pulse pressure, or TCM labels.
public struct PulseSignalFeatures: Codable, Equatable, Sendable {
    public let intervalsSeconds: [Double]
    public init?(intervalsSeconds: [Double]) {
        guard (5...180).contains(intervalsSeconds.count),
              intervalsSeconds.allSatisfy({ $0.isFinite && (0.33...1.5).contains($0) }) else { return nil }
        self.intervalsSeconds = intervalsSeconds
    }
    private enum CodingKeys: String, CodingKey { case intervalsSeconds }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let intervals = try values.decode([Double].self, forKey: .intervalsSeconds)
        guard let validated = Self(intervalsSeconds: intervals) else {
            throw DecodingError.dataCorruptedError(forKey: .intervalsSeconds, in: values,
                debugDescription: "Invalid accepted optical interval sequence")
        }
        self = validated
    }
    public var medianMilliseconds: Double {
        let sorted = intervalsSeconds.sorted(), mid = sorted.count / 2
        return 1000 * (sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid])
    }
    public var minimumMilliseconds: Double { (intervalsSeconds.min() ?? 0) * 1000 }
    public var maximumMilliseconds: Double { (intervalsSeconds.max() ?? 0) * 1000 }
    public var segmentDuration: Double { intervalsSeconds.reduce(0, +) }
    public var coefficientOfVariation: Double {
        let mean = segmentDuration / Double(intervalsSeconds.count)
        guard mean > 0 else { return 0 }
        return sqrt(intervalsSeconds.reduce(0) { $0 + pow($1 - mean, 2) } / Double(intervalsSeconds.count)) / mean
    }
    public func coverage(of duration: Double) -> Double? {
        guard duration.isFinite, duration > 0, segmentDuration <= duration + 0.001 else { return nil }
        return min(1, segmentDuration / duration)
    }
}
