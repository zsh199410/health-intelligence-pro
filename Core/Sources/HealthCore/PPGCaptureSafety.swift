import Foundation

/// Wall-clock safety independent of camera presentation timestamps and progress.
public enum PPGCaptureSafety {
    public static let maximumIlluminationSeconds = 45.0
    public static let maximumFrameSilenceSeconds = 1.5
    public enum Failure: String { case illuminationLimit = "S-LIGHT-LIMIT", stalledFrames = "S-NO-FRAMES", invalidClock = "S-CLOCK" }
    public static func failure(now: Double, started: Double, lastFrame: Double?) -> Failure? {
        guard now.isFinite, started.isFinite, now >= started,
              lastFrame.map({ $0.isFinite && $0 >= started && $0 <= now }) ?? true else { return .invalidClock }
        if now - started >= maximumIlluminationSeconds { return .illuminationLimit }
        if now - (lastFrame ?? started) >= maximumFrameSilenceSeconds { return .stalledFrames }
        return nil
    }
}
