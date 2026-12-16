import Foundation

/// Scalar measurements extracted on-device from one camera region of interest.
public struct PPGCameraFrame {
    /// Monotonic presentation time in seconds, relative to this acquisition.
    public let timestamp: TimeInterval
    /// Mean red-channel intensity normalized to 0...1.
    public let redLevel: Double
    /// Fraction of red-channel pixels at either digital limit.
    public let clippedFraction: Double

    /// Half-differences in normalized mean red level: left minus right, top minus bottom.
    /// Optional for scalar-only recordings. No images or pixel locations are retained.
    public let spatialContrast: SIMD2<Double>?

    /// Mean green/blue intensity normalized to 0...1, for coverage diagnostics.
    public let greenLevel: Double
    public let blueLevel: Double
    /// Whether this frame passed the red-dominant fingertip contact heuristic.
    public let contact: Bool

    public init(timestamp: TimeInterval, redLevel: Double, clippedFraction: Double,
                spatialContrast: SIMD2<Double>? = nil,
                greenLevel: Double = 0, blueLevel: Double = 0, contact: Bool = false) {
        self.timestamp = timestamp
        self.redLevel = redLevel
        self.clippedFraction = clippedFraction
        self.spatialContrast = spatialContrast
        self.greenLevel = greenLevel
        self.blueLevel = blueLevel
        self.contact = contact
    }
}

/// Desensitized acquisition summary for review. Channel means and fractions
/// only; no images, pixel locations or health conclusions.
public struct PPGDiagnostics: Equatable {
    public let frameCount: Int
    public let duration: TimeInterval
    public let framesPerSecond: Double
    public let meanRed: Double
    public let meanGreen: Double
    public let meanBlue: Double
    public let meanClippedFraction: Double
    public let contactFraction: Double

    public init(frameCount: Int, duration: TimeInterval, framesPerSecond: Double,
                meanRed: Double, meanGreen: Double, meanBlue: Double,
                meanClippedFraction: Double, contactFraction: Double) {
        self.frameCount = frameCount
        self.duration = duration
        self.framesPerSecond = framesPerSecond
        self.meanRed = meanRed
        self.meanGreen = meanGreen
        self.meanBlue = meanBlue
        self.meanClippedFraction = meanClippedFraction
        self.contactFraction = contactFraction
    }
}

/// Exploratory acquisition checks for a short camera window. Passing only
/// indicates that the samples can proceed to later waveform analysis.
/// The thresholds require calibration against actual device recordings.
public enum PPGCaptureQuality {
    public enum Result: Equatable {
        case invalidFrame
        case insufficientDuration
        case irregularTiming
        case excessiveClipping
        case flatSignal
        case unstableContact
        case readyForAnalysis

        /// Stable rejection reason code for desensitized review summaries.
        public var code: String {
            switch self {
            case .invalidFrame: return "Q-INV"
            case .insufficientDuration: return "Q-DUR"
            case .irregularTiming: return "Q-TIME"
            case .excessiveClipping: return "Q-CLIP"
            case .flatSignal: return "Q-FLAT"
            case .unstableContact: return "Q-CONTACT"
            case .readyForAnalysis: return "Q-OK"
            }
        }
    }

    public static func diagnostics(_ frames: [PPGCameraFrame]) -> PPGDiagnostics? {
        guard let first = frames.first, let last = frames.last, !frames.isEmpty else { return nil }
        let count = Double(frames.count)
        let duration = max(0, last.timestamp - first.timestamp)
        return PPGDiagnostics(
            frameCount: frames.count,
            duration: duration,
            framesPerSecond: duration > 0 ? Double(frames.count - 1) / duration : 0,
            meanRed: frames.reduce(0) { $0 + $1.redLevel } / count,
            meanGreen: frames.reduce(0) { $0 + $1.greenLevel } / count,
            meanBlue: frames.reduce(0) { $0 + $1.blueLevel } / count,
            meanClippedFraction: frames.reduce(0) { $0 + $1.clippedFraction } / count,
            contactFraction: Double(frames.filter { $0.contact }.count) / count)
    }

    /// Expects frames in capture order, with timestamps taken from the camera.
    public static func assess(_ frames: [PPGCameraFrame]) -> Result {
        guard let first = frames.first, let last = frames.last else { return .insufficientDuration }
        var previous: TimeInterval?
        var baseline = first.redLevel
        var contrastBaseline = first.spatialContrast ?? .zero
        var commonEnergy = 0.0
        var contrastEnergy = SIMD2<Double>.zero
        var contrastCorrelation = SIMD2<Double>.zero
        var redAC: [Double] = []
        var greenAC: [Double] = []
        var greenBaseline = first.greenLevel
        var largestGap = 0.0
        var clippedFrames = 0
        var mean = 0.0
        var squaredDeviations = 0.0
        var greenMean = 0.0
        var greenSquaredDeviations = 0.0

        for (index, frame) in frames.enumerated() {
            guard frame.timestamp.isFinite,
                  (0...1).contains(frame.redLevel),
                  (0...1).contains(frame.greenLevel),
                  (0...1).contains(frame.blueLevel),
                  (0...1).contains(frame.clippedFraction) else { return .invalidFrame }
            guard (frame.spatialContrast == nil) == (first.spatialContrast == nil) else { return .invalidFrame }
            if let contrast = frame.spatialContrast {
                guard (-0.5...0.5).contains(contrast.x), (-0.5...0.5).contains(contrast.y) else {
                    return .invalidFrame
                }
            }
            if let previous {
                let gap = frame.timestamp - previous
                guard gap > 0 else { return .irregularTiming }
                largestGap = max(largestGap, gap)
                if let contrast = frame.spatialContrast {
                    // Compare common pulsation energy to changing left/right or top/bottom
                    // contrast. Remove static illumination and weight by real elapsed time.
                    let alpha = 1 - exp(-gap / 0.4)
                    baseline += alpha * (frame.redLevel - baseline)
                    contrastBaseline += alpha * (contrast - contrastBaseline)
                    let ac = frame.redLevel - baseline
                    let differential = contrast - contrastBaseline
                    commonEnergy += ac * ac * gap
                    contrastEnergy += differential * differential * gap
                    contrastCorrelation += differential * ac * gap
                    greenBaseline += alpha * (frame.greenLevel - greenBaseline)
                    redAC.append(ac)
                    greenAC.append(frame.greenLevel - greenBaseline)
                }
            }
            // A high-rate burst must not hide a low-rate section of the recording.
            if index >= 18 && frame.timestamp - frames[index - 18].timestamp > 1.0 {
                return .irregularTiming
            }
            previous = frame.timestamp
            if frame.clippedFraction >= 0.5 { clippedFrames += 1 }

            let delta = frame.redLevel - mean
            mean += delta / Double(index + 1)
            squaredDeviations += delta * (frame.redLevel - mean)
            let greenDelta = frame.greenLevel - greenMean
            greenMean += greenDelta / Double(index + 1)
            greenSquaredDeviations += greenDelta * (frame.greenLevel - greenMean)
        }

        let duration = last.timestamp - first.timestamp
        guard duration >= 8 else { return .insufficientDuration }
        guard Double(frames.count - 1) / duration >= 20, largestGap <= 0.15 else {
            return .irregularTiming
        }
        guard Double(clippedFrames) / Double(frames.count) < 0.1 else { return .excessiveClipping }
        // Flat means no channel carries variation. A saturated-flat red
        // channel with a live green pulsation is analyzable by the
        // estimator's per-channel bars; red-only flatness over-rejected it.
        guard sqrt(squaredDeviations / Double(frames.count)) >= 0.0005
                || sqrt(greenSquaredDeviations / Double(frames.count)) >= 0.0005
        else { return .flatSignal }
        if first.spatialContrast != nil && max(contrastEnergy.x, contrastEnergy.y) > 0.64 * commonEnergy {
            // Spatial contrast energy alone over-rejects weak-signal
            // recordings: at low torch levels the common pulsation energy
            // is small, so uncorrelated contrast noise dominates the ratio
            // even when a clear periodic pulse is present (owner device,
            // 2026-12-15). Keep rejecting when the contrast change is
            // itself the apparent pulse (strongly correlated with the
            // common signal, e.g. one-sided periodic contact change),
            // when contrast dwarfs the common signal (finger moving), or
            // when no strong periodicity exists. Otherwise let the
            // estimator judge; its acceptance bars are unchanged.
            let dominant = contrastEnergy.x >= contrastEnergy.y ? 0 : 1
            let contrast = dominant == 0 ? contrastEnergy.x : contrastEnergy.y
            let covariance = dominant == 0 ? contrastCorrelation.x : contrastCorrelation.y
            let correlation = commonEnergy > 0 && contrast > 0
                ? abs(covariance) / sqrt(commonEnergy * contrast) : 1
            let fps = Double(frames.count - 1) / duration
            let periodic = max(Self.periodicity(redAC, fps: fps),
                               Self.periodicity(greenAC, fps: fps)) >= 0.45
            if contrast > 4 * commonEnergy || correlation > 0.7 || !periodic {
                return .unstableContact
            }
        }
        return .readyForAnalysis
    }

    /// Strongest normalized autocorrelation at lags corresponding to
    /// 43-150 beats per minute. Near 1 for a clean periodic pulse,
    /// near 0 for drift or noise.
    static func periodicity(_ values: [Double], fps: Double) -> Double {
        guard values.count >= 48, fps > 0 else { return 0 }
        // Linear detrend first so a slow ramp cannot score as periodic.
        let count = Double(values.count)
        let meanIndex = (count - 1) / 2
        let mean = values.reduce(0, +) / count
        let denominator = values.indices.reduce(0.0) {
            $0 + (Double($1) - meanIndex) * (Double($1) - meanIndex)
        }
        let slope = denominator > 0 ? values.indices.reduce(0.0) {
            $0 + (Double($1) - meanIndex) * (values[$1] - mean)
        } / denominator : 0
        let centered = values.indices.map {
            values[$0] - mean - slope * (Double($0) - meanIndex)
        }
        // Pure drift detrends to numerical noise; that is not periodicity.
        let residualVariance = centered.reduce(0.0) { $0 + $1 * $1 } / count
        guard residualVariance > 1e-12 else { return 0 }
        let minLag = max(1, Int((0.4 * fps).rounded()))
        let maxLag = min(values.count / 2, Int((1.4 * fps).rounded()))
        guard maxLag > minLag else { return 0 }
        var best = 0.0
        for lag in minLag...maxLag {
            var numerator = 0.0, left = 0.0, right = 0.0
            for index in 0..<(centered.count - lag) {
                numerator += centered[index] * centered[index + lag]
                left += centered[index] * centered[index]
                right += centered[index + lag] * centered[index + lag]
            }
            if left > 0, right > 0 {
                best = max(best, numerator / sqrt(left * right))
            }
        }
        return best
    }
}
