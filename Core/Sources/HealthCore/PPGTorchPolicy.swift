import Foundation

/// Pure torch-level policy for fingertip capture, extracted for testing.
///
/// Owner-device evidence (2026-12-15): twelve consecutive rejections at
/// adaptive levels 0.20-0.35 (blue mean 0.04-0.07, only 6-9 peaks),
/// while earlier successes all ran at 0.50. The old rule stepped down
/// whenever mean red exceeded 0.78, which fires in normal fingertip
/// recordings and starves the signal. During acquisition the level is
/// therefore floored at 0.50; only near-saturation (mean red above 0.85
/// or heavy clipping) steps down, one level at a time. Positioning may
/// still use low levels.
public enum PPGTorchPolicy {
    public static let levels: [Float] = [0.05, 0.1, 0.2, 0.35, 0.5]
    public static let acquisitionFloor: Float = 0.5

    public static func nextLevel(current: Float, meanRed: Double,
                                 meanClipped: Double, acquiring: Bool) -> Float {
        guard let index = levels.firstIndex(of: current) else {
            return acquiring ? acquisitionFloor : current
        }
        let saturated = meanRed > 0.85 || meanClipped > 0.1
        if acquiring {
            if saturated {
                return levels[max(0, index - 1)]
            }
            return max(current, acquisitionFloor)
        }
        if meanClipped > 0.1 || meanRed > 0.78 {
            return levels[max(0, index - 1)]
        }
        if meanRed < 0.45 {
            return levels[min(levels.count - 1, index + 1)]
        }
        return current
    }
}
