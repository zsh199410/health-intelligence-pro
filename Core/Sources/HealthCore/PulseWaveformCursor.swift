import Foundation

/// Cursor is an actual sample, never interpolated across a missing segment.
public enum PulseWaveformCursor {
    public static func sample(in trace: PulseArchive.Trace, at seconds: Double) -> PulseArchive.Trace.Point? {
        guard seconds.isFinite, let last = trace.points.last, seconds >= 0, seconds <= last.seconds else { return nil }
        guard let segment = trace.segments.first(where: { ($0.first?.seconds ?? .infinity) <= seconds && ($0.last?.seconds ?? -.infinity) >= seconds }) else { return nil }
        return segment.min { abs($0.seconds - seconds) < abs($1.seconds - seconds) }
    }
}
