import Foundation

/// Experimental owner-calibrated optical light-leak heuristic. This is not
/// a measured illumination level (lux), vascular feature or medical finding.
/// Reuses the placement thresholds; no new exposure or pulse estimator limits.
public enum PulseAmbientQuality {
    public static let greenThreshold = 0.12
    public static let blueThreshold = 0.15
    public static let minimumContactFraction = 0.5
    public static func suspected(contactFraction: Double, meanGreen: Double, meanBlue: Double) -> Bool {
        guard contactFraction.isFinite, meanGreen.isFinite, meanBlue.isFinite,
              (0...1).contains(contactFraction), (0...1).contains(meanGreen), (0...1).contains(meanBlue) else { return false }
        return contactFraction >= minimumContactFraction &&
            (meanGreen > greenThreshold || meanBlue > blueThreshold)
    }

    /// Continuous suspicious segments using the actual camera frame timestamps.
    /// Gaps, low contact or invalid timestamps break a run; no interpolation.
    public struct Assessment: Equatable, Sendable {
        public let suspiciousFrameCount: Int
        public let frameCount: Int
        public let longestSuspiciousSeconds: Double
        public var fraction: Double { frameCount == 0 ? 0 : Double(suspiciousFrameCount) / Double(frameCount) }
    }
    public static func assess(_ frames: [PPGCameraFrame]) -> Assessment? {
        guard frames.count >= 2,
              frames.allSatisfy({ $0.timestamp.isFinite && $0.greenLevel.isFinite && $0.blueLevel.isFinite && (0...1).contains($0.greenLevel) && (0...1).contains($0.blueLevel) }),
              zip(frames.dropFirst(), frames).allSatisfy({ $0.0.timestamp > $0.1.timestamp }) else { return nil }
        var count = 0, longest = 0.0
        var runStart: Double?, previous: Double?
        for frame in frames {
            let flag = suspected(contactFraction: frame.contact ? 1 : 0, meanGreen: frame.greenLevel, meanBlue: frame.blueLevel)
            if flag {
                count += 1
                if runStart == nil || previous.map({ frame.timestamp - $0 > 0.15 }) != false {
                    runStart = frame.timestamp
                }
                longest = max(longest, frame.timestamp - (runStart ?? frame.timestamp))
            } else { runStart = nil }
            previous = frame.timestamp
        }
        return Assessment(suspiciousFrameCount: count, frameCount: frames.count, longestSuspiciousSeconds: longest)
    }
}
