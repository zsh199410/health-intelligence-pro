import AVFoundation
import Combine
import HealthCore
import UIKit

/// Session, capture state and sample callbacks are confined to one serial queue.
/// Presentation snapshots are published on the main thread.
///
/// Acquisition runs a short settle phase first (torch adaptation, exposure
/// lock, head frames discarded) and then the analysis window. Quality bars
/// are unchanged; the settle phase only stops illumination and placement
/// transients from being judged as signal instability.
final class PPGCameraCapture: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let settleDuration: TimeInterval = 2
    static let duration: TimeInterval = 12
    let measurementDuration: TimeInterval
    private var totalDuration: TimeInterval { Self.settleDuration + measurementDuration }

    init(precision: Bool = false) {
        measurementDuration = precision ? PulsePrecisionSeries.targetDuration : Self.duration
        super.init()
    }

    enum Stage: Equatable {
        case idle, requestingPermission, preparing, acquiring, completed, stopped, failed

        var isBusy: Bool {
            self == .requestingPermission || self == .preparing || self == .acquiring
        }
    }

    /// Publish a coherent snapshot, so a new attempt cannot display an old
    /// estimate beside new frames or report success before hardware teardown.
    struct Snapshot {
        let stage: Stage
        let message: String
        var elapsed: TimeInterval = 0
        var waveform: [PPGCameraFrame] = []
        var estimate: PPGPulseEstimator.Estimate?
        var acquisitionWindow: ClosedRange<Date>?
        var diagnostics: PPGDiagnostics?
        var rejectCode: String?
        var torchLevel: Float?
        var peakCount: Int?
        var intervalCV: Double?
        var channel: String?
    }

    private var lastCovered: Bool?
    @Published private(set) var snapshot = Snapshot(stage: .idle, message: "等待开始采集")
    var busy: Bool { snapshot.stage.isBusy }

    private var clockAnchor: (pts: TimeInterval, date: Date)?
    private var lastFrameReceivedAt: TimeInterval?
    private var startedAt: TimeInterval?
    private var measureStartedAt: TimeInterval?
    private var coveredSince: TimeInterval?
    private var torchLevel: Float = 0.1
    private var configureAttempts = 0
    private var sessionRebuilds = 0
    private var rebuildPending = false
    private var tickScheduled = false
    private var lastTorchAdaptAt: TimeInterval?
    private var sessionObservers: [NSObjectProtocol] = []
    private let queue = DispatchQueue(label: "health.ppg.capture")
    private var captureID: UUID?
    private var session: AVCaptureSession?
    private var camera: AVCaptureDevice?
    private var output: AVCaptureVideoDataOutput?
    private var frames = [PPGCameraFrame]()

    func start() {
        queue.async {
            guard self.captureID == nil else { return }
            let id = UUID()
            self.captureID = id
            self.frames.removeAll()
            self.clockAnchor = nil
            self.startedAt = nil
            self.lastFrameReceivedAt = nil
            self.measureStartedAt = nil
            self.coveredSince = nil
            self.lastCovered = nil
            self.torchLevel = 0.1
            self.configureAttempts = 0
            self.sessionRebuilds = 0
            self.rebuildPending = false
            self.lastTorchAdaptAt = nil
            self.publish(Snapshot(stage: .requestingPermission, message: "等待相机权限"))
            AVCaptureDevice.requestAccess(for: .video) { allowed in
                self.queue.async {
                    guard self.captureID == id else { return }
                    guard allowed else {
                        self.finish("相机权限未开启，请在系统设置中允许访问后重试。")
                        return
                    }
                    self.publish(Snapshot(stage: .preparing, message: "正在准备后置相机与补光灯"))
                    self.configure(id: id)
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.captureID != nil {
                self.finish("采集已停止，本次未生成结果。", stage: .stopped)
            }
        }
    }

    private func configure(id: UUID) {
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            finish("设备温度较高，请稍后重试。")
            return
        }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              camera.hasTorch else {
            retryConfigure(id: id,
                message: "未找到带补光灯的后置相机，请稍等几秒再测。")
            return
        }
        let input: AVCaptureDeviceInput
        do {
            input = try AVCaptureDeviceInput(device: camera)
        } catch {
            retryConfigure(id: id,
                message: "后置相机暂时不可用（可能被其他 App 占用或补光灯过热保护）：请关闭其他正在使用相机的 App，稍等几秒再测。")
            return
        }

        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        guard session.canAddInput(input) else {
            retryConfigure(id: id, message: "无法连接相机输入，请稍等几秒再测。")
            return
        }
        session.addInput(input)
        guard session.canAddOutput(output) else {
            session.removeInput(input)
            retryConfigure(id: id, message: "无法读取相机画面，请稍等几秒再测。")
            return
        }
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        self.session = session
        self.camera = camera
        self.output = output
        session.startRunning()
        guard session.isRunning else {
            teardownSession()
            retryConfigure(id: id, message: "相机启动失败，请稍后重试。")
            return
        }
        observeSession(id: id, session: session)

        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            try camera.setTorchModeOn(level: torchLevel)
        } catch {
            teardownSession()
            retryConfigure(id: id,
                message: "补光灯暂时不可用（可能过热保护或被其他 App 占用），请稍等几秒再测。")
            return
        }

        if let clock = session.synchronizationClock {
            let pts = CMClockGetTime(clock).seconds
            if pts.isFinite { clockAnchor = (pts, Date()) }
        }
        startedAt = ProcessInfo.processInfo.systemUptime
        publish(Snapshot(stage: .acquiring, message: "请将指腹盖严镜头和闪光灯，放好后自动开始。",
                         torchLevel: torchLevel))
        scheduleTick(id: id)
    }

    /// Another app may briefly hold the camera/torch, and a session
    /// torn down by screen lock can fail its first rebuild; retry the
    /// whole configure with backoff before giving up (owner saw repeated
    /// "camera unavailable" after auto screen lock on 2026-12-15).
    private func retryConfigure(id: UUID, message: String) {
        guard captureID == id else { return }
        let delays: [TimeInterval] = [0.8, 1.6, 3.2]
        if configureAttempts < delays.count {
            let delay = delays[configureAttempts]
            configureAttempts += 1
            teardownSession()
            publish(Snapshot(stage: .preparing,
                             message: "相机暂时不可用，正在重试…"))
            queue.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.captureID == id else { return }
                self.configure(id: id)
            }
        } else {
            finish(message)
        }
    }

    private func teardownSession() {
        for observer in sessionObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        sessionObservers.removeAll()
        output?.setSampleBufferDelegate(nil, queue: nil)
        session?.stopRunning()
        if let session {
            for input in session.inputs { session.removeInput(input) }
            for output in session.outputs { session.removeOutput(output) }
        }
        session = nil
        output = nil
        camera = nil
    }

    /// Rebuild from scratch after an interruption/runtime error that hit
    /// before the analysis window (positioning or the discarded settle
    /// head). Mid-analysis interruptions still finish: frames already
    /// collected cannot be spliced across a gap. Returns false when the
    /// rebuild budget is spent or analysis is already under way.
    @discardableResult
    private func rebuildSession(id: UUID) -> Bool {
        guard captureID == id, !rebuildPending, sessionRebuilds < 2 else { return false }
        let inSettle = measureStartedAt.map {
            ProcessInfo.processInfo.systemUptime - $0 < Self.settleDuration
        } ?? false
        guard measureStartedAt == nil || inSettle else { return false }
        rebuildPending = true
        sessionRebuilds += 1
        measureStartedAt = nil
        coveredSince = nil
        frames.removeAll()
        teardownSession()
        publish(Snapshot(stage: .preparing,
                         message: "相机已恢复，正在重新准备…"))
        queue.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self, self.captureID == id else { return }
            self.rebuildPending = false
            guard self.session == nil else { return }
            self.startedAt = ProcessInfo.processInfo.systemUptime
            self.lastFrameReceivedAt = nil
            self.configure(id: id)
        }
        return true
    }

    private func observeSession(id: UUID, session: AVCaptureSession) {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            AVCaptureSession.interruptionEndedNotification,
            AVCaptureSession.runtimeErrorNotification
        ]
        for name in names {
            let observer = center.addObserver(forName: name, object: session,
                                              queue: nil) { [weak self] _ in
                guard let self else { return }
                self.queue.async {
                    guard self.session === session else { return }
                    self.rebuildSession(id: id)
                }
            }
            sessionObservers.append(observer)
        }
    }

    private func adaptTorch(id: UUID) {
        guard captureID == id, let camera else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastTorchAdaptAt, now - last < 0.6 { return }
        lastTorchAdaptAt = now
        let recent = Array(frames.suffix(15))
        let meanRed = recent.isEmpty ? 0
            : recent.reduce(0) { $0 + $1.redLevel } / Double(recent.count)
        let meanClipped = recent.isEmpty ? 0
            : recent.reduce(0) { $0 + $1.clippedFraction } / Double(recent.count)
        // Acquisition floors the torch at 0.50 (saturation protection
        // aside); see PPGTorchPolicy for the device evidence.
        let level = PPGTorchPolicy.nextLevel(
            current: torchLevel, meanRed: meanRed,
            meanClipped: meanClipped, acquiring: measureStartedAt != nil)
        guard level != torchLevel else { return }
        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            try camera.setTorchModeOn(level: level)
            torchLevel = level
        } catch {
            // Keep the current level; diagnostics still record what was used.
        }
    }

    private func lockCameraSettings(id: UUID) {
        guard captureID == id, let camera else { return }
        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            if camera.isExposureModeSupported(.locked) { camera.exposureMode = .locked }
            if camera.isWhiteBalanceModeSupported(.locked) { camera.whiteBalanceMode = .locked }
            if camera.isFocusModeSupported(.locked) { camera.focusMode = .locked }
        } catch {
            // Locking is best-effort; quality gates still judge the result.
        }
    }

    /// Monotonic elapsed time is a progress indication, not signal quality.
    /// The timer also checks conditions when no camera frames arrive.
    private func scheduleTick(id: UUID) {
        // One tick chain per capture: a rebuild's configure must not
        // spawn a second chain beside the surviving one.
        guard !tickScheduled else { return }
        tickScheduled = true
        queue.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.tick(id: id)
        }
    }

    private func tick(id: UUID) {
        tickScheduled = false
        guard captureID == id, let startedAt else { return }
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            finish("设备温度升高，采集已停止。")
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        if rebuildPending {
            scheduleTick(id: id)
            return
        }
        guard session?.isRunning == true, session?.isInterrupted == false else {
            // The 0.2s tick used to finish here before interruptionEnded
            // could trigger a rebuild, so a brief lock/call during
            // positioning was unrecoverable despite the rebuild path.
            if rebuildSession(id: id) {
                scheduleTick(id: id)
            } else {
                finish("相机采集被中断，请重新测量。")
            }
            return
        }
        // Illumination safety counts continuous covered acquisition:
        // positioning time before measure start must not eat the budget
        // (precision runs 32s; >13s positioning tripped the 45s limit
        // mid-measurement). Positioning itself is capped below.
        let safetyStarted = measureStartedAt.map { $0 - Self.settleDuration } ?? startedAt
        if let failure = PPGCaptureSafety.failure(now: now, started: safetyStarted, lastFrame: lastFrameReceivedAt) {
            let message = failure == .illuminationLimit
                ? "补光已达安全时限，已停止。请移开手指休息后重试。"
                : "相机未持续提供新画面，已关闭补光，请重新测量。"
            finish(message, rejectCode: failure.rawValue)
            return
        }
        if measureStartedAt == nil {
            if now - startedAt > 40 {
                finish("长时间未盖严，请调整手指位置后重试。")
                return
            }
            let recent = Array(frames.suffix(24))
            let contactRatio = recent.isEmpty ? 0
                : Double(recent.filter(\.contact).count) / Double(recent.count)
            let meanRed = recent.isEmpty ? 0
                : recent.reduce(0) { $0 + $1.redLevel } / Double(recent.count)
            let meanGreen = recent.isEmpty ? 0
                : recent.reduce(0) { $0 + $1.greenLevel } / Double(recent.count)
            let meanBlue = recent.isEmpty ? 0
                : recent.reduce(0) { $0 + $1.blueLevel } / Double(recent.count)
            // Ambient light leaking around the fingers raises green/blue
            // far above the torch-only level; owner-verified that shading
            // the camera restores a clean signal in bright rooms.
            let ambientLeak = PulseAmbientQuality.suspected(contactFraction: contactRatio, meanGreen: meanGreen, meanBlue: meanBlue)
            if contactRatio >= 0.9 && meanRed >= 0.3 && meanRed <= 0.85 && !ambientLeak {
                if coveredSince == nil { coveredSince = now }
                if let since = coveredSince, now - since >= 1.0 {
                    measureStartedAt = now
                    frames.removeAll()
                    adaptTorch(id: id)
                    DispatchQueue.main.async {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    queue.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.adaptTorch(id: id) }
                    queue.asyncAfter(deadline: .now() + 1.0) { [weak self] in self?.adaptTorch(id: id) }
                    queue.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.lockCameraSettings(id: id) }
                }
            } else {
                coveredSince = nil
                // Adapt both ways: a saturated fingertip (meanRed above
                // the 0.85 start gate) previously never stepped the torch
                // down during positioning and could only time out.
                let meanClipped = recent.isEmpty ? 0
                    : recent.reduce(0) { $0 + $1.clippedFraction } / Double(recent.count)
                if contactRatio >= 0.5 && (meanRed < 0.3 || meanRed > 0.85 || meanClipped > 0.1) {
                    adaptTorch(id: id)
                }
            }
            let visible = Array(frames.suffix(96))
            let contrast = recent.isEmpty ? SIMD2<Double>.zero
                : recent.reduce(SIMD2<Double>.zero) { $0 + ($1.spatialContrast ?? .zero) }
                    / Double(recent.count)
            var hint = "请将指腹盖严镜头和闪光灯，放好后自动开始。"
            if coveredSince != nil {
                hint = "位置良好，保持静止，马上开始…"
            } else if ambientLeak {
                hint = "环境光太强：用另一只手遮住镜头周围，或到暗一点的地方再测。"
            } else if abs(contrast.x) > 0.04 || abs(contrast.y) > 0.04 {
                // Brighter side is leaking light; move the fingertip toward it.
                var moves: [String] = []
                if contrast.x > 0.04 { moves.append("向左移一点") }
                if contrast.x < -0.04 { moves.append("向右移一点") }
                if contrast.y > 0.04 { moves.append("向上移一点") }
                if contrast.y < -0.04 { moves.append("向下移一点") }
                hint = moves.joined(separator: "，") + "，盖严漏光的一侧。"
            } else if contactRatio >= 0.5 && meanRed < 0.3 {
                hint = "有点暗：手指轻一点，别用力压，补光正在增强。"
            } else if contactRatio < 0.5 {
                hint = "还没盖严：指腹完全覆盖镜头和闪光灯，轻贴勿压。"
            }
            publish(Snapshot(
                stage: .acquiring,
                message: hint,
                elapsed: 0,
                waveform: visible,
                torchLevel: torchLevel))
            scheduleTick(id: id)
            return
        }
        let totalElapsed = max(0, now - (measureStartedAt ?? now))
        if totalElapsed >= totalDuration {
            complete()
            return
        }

        let visible: [PPGCameraFrame]
        if let timestamp = frames.last?.timestamp {
            visible = Array(frames.filter { timestamp - $0.timestamp <= 4 })
        } else {
            visible = []
        }
        let settling = totalElapsed < Self.settleDuration
        if settling { adaptTorch(id: id) }
        let recent = Array(frames.suffix(24))
        let contactRatio = recent.isEmpty ? 0
            : Double(recent.filter(\.contact).count) / Double(recent.count)
        let meanRed = recent.isEmpty ? 0
            : recent.reduce(0) { $0 + $1.redLevel } / Double(recent.count)
        let meanGreen = recent.isEmpty ? 0 : recent.reduce(0) { $0 + $1.greenLevel } / Double(recent.count)
        let meanBlue = recent.isEmpty ? 0 : recent.reduce(0) { $0 + $1.blueLevel } / Double(recent.count)
        let ambientLeak = PulseAmbientQuality.suspected(contactFraction: contactRatio, meanGreen: meanGreen, meanBlue: meanBlue)
        let guidance: String
        if ambientLeak {
            guidance = "疑似漏光，请用另一只手遮住镜头周围，保持指腹轻贴。"
        } else if contactRatio < 0.5 {
            guidance = "未盖严：请将指腹完全覆盖镜头和闪光灯。"
        } else if meanRed < 0.3 {
            guidance = "信号偏暗：补光正在增强，轻贴勿压。"
        } else if settling {
            guidance = "覆盖良好，正在稳定补光与曝光，保持静止。"
        } else {
            guidance = "覆盖良好，采集中，请保持手指静止。"
        }
        let covered = contactRatio >= 0.5
        if lastCovered != covered {
            if lastCovered != nil {
                DispatchQueue.main.async {
                    UINotificationFeedbackGenerator()
                        .notificationOccurred(covered ? .success : .warning)
                }
            }
            lastCovered = covered
        }
        publish(Snapshot(
            stage: .acquiring,
            message: guidance,
            elapsed: max(0, totalElapsed - Self.settleDuration),
            waveform: visible,
            diagnostics: PPGCaptureQuality.diagnostics(analysisFrames()),
            torchLevel: torchLevel))
        scheduleTick(id: id)
    }

    /// Frames after the settle head. Frame timestamps are camera presentation
    /// times, so differences are valid even though the origin is arbitrary.
    private func analysisFrames() -> [PPGCameraFrame] {
        guard let first = frames.first else { return [] }
        return frames.filter { $0.timestamp - first.timestamp >= Self.settleDuration }
    }

    private func complete() {
        let analysis = analysisFrames()
        let diagnostics = PPGCaptureQuality.diagnostics(analysis)
            ?? PPGCaptureQuality.diagnostics(frames)
        if measurementDuration > Self.duration,
           (diagnostics?.duration ?? 0) < PulsePrecisionSeries.minimumMeasuredDuration {
            finish("有效采集不足 29 秒，请重测本轮。", waveform: analysis,
                   diagnostics: diagnostics, rejectCode: "P-DURATION")
            return
        }
        let quality = PPGCaptureQuality.assess(analysis)
        guard quality == .readyForAnalysis else {
            finish(description(for: quality), waveform: analysis,
                   diagnostics: diagnostics, rejectCode: quality.code)
            return
        }
        let diagnosis = PPGPulseEstimator.diagnose(analysis)
        guard let estimate = diagnosis.estimate else {
            let message = diagnosis.reasonCode == "E-CHANNEL-CONFLICT"
                ? "颜色通道检出的脉率不一致，请遮光、轻贴并保持静止后重测。"
                : "未提取到足够稳定的脉搏间期，请保持静止后重测。"
            finish(message, waveform: analysis,
                   diagnostics: diagnostics, rejectCode: diagnosis.reasonCode,
                   peakCount: diagnosis.peakCount, intervalCV: diagnosis.intervalCV,
                   channel: diagnosis.channel)
            return
        }
        // Contact is judged over the accepted stable segment actually
        // reported, not the whole window: a brief lift in the discarded
        // tail no longer voids a fully covered segment. The 0.90 bar
        // itself is unchanged.
        if let segStart = diagnosis.segmentStartTime,
           let segEnd = diagnosis.segmentEndTime {
            let segmentFrames = analysis.filter {
                $0.timestamp >= segStart && $0.timestamp <= segEnd
            }
            let segmentContact = segmentFrames.isEmpty ? 0
                : Double(segmentFrames.filter(\.contact).count) / Double(segmentFrames.count)
            guard segmentContact >= 0.90 else {
                finish("指尖覆盖信号不稳定，请调整位置后重测。", waveform: analysis,
                       diagnostics: diagnostics, rejectCode: "C-COVERAGE",
                       peakCount: diagnosis.peakCount,
                       intervalCV: diagnosis.intervalCV, channel: diagnosis.channel)
                return
            }
        }
        var window: ClosedRange<Date>?
        if let anchor = clockAnchor, let first = analysis.first, let last = analysis.last {
            let start = anchor.date.addingTimeInterval(first.timestamp - anchor.pts)
            let end = anchor.date.addingTimeInterval(last.timestamp - anchor.pts)
            if end >= start { window = start...end }
        }
        // Capture the whole actual time-stamped analysis window, not the
        // four-second preview. Only an accepted result retains its frames.
        finish("本次信号通过实验初筛。", stage: .completed,
               waveform: analysis, estimate: estimate, window: window,
               diagnostics: diagnostics, peakCount: diagnosis.peakCount,
               intervalCV: diagnosis.intervalCV, channel: diagnosis.channel)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard output === self.output, captureID != nil else { return }
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            finish("设备温度升高，采集已停止。")
            return
        }
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer),
              CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess else { return }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        let width = CVPixelBufferGetWidth(buffer)
        let height = CVPixelBufferGetHeight(buffer)
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        var leftSum = 0, topSum = 0
        var leftCount = 0, topCount = 0
        var sum = 0
        var green = 0
        var blue = 0
        var clipped = 0
        var count = 0
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        for y in stride(from: height * 3 / 8, to: height * 5 / 8, by: 4) {
            for x in stride(from: width * 3 / 8, to: width * 5 / 8, by: 4) {
                let offset = y * rowBytes + x * 4
                let red = Int(pixels[offset + 2])
                green += Int(pixels[offset + 1])
                blue += Int(pixels[offset])
                sum += red
                if x < width / 2 { leftSum += red; leftCount += 1 }
                if y < height / 2 { topSum += red; topCount += 1 }
                if red == 0 || red == 255 { clipped += 1 }
                count += 1
            }
        }
        guard leftCount > 0, topCount > 0, count > leftCount, count > topCount else { return }
        let horizontal = Double(leftSum) / Double(leftCount) - Double(sum - leftSum) / Double(count - leftCount)
        let vertical = Double(topSum) / Double(topCount) - Double(sum - topSum) / Double(count - topCount)
        let timestamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard timestamp.isFinite else { finish("相机帧时间异常，请重测。"); return }
        // Queued pre-illumination frames fall inside the settle head and are
        // discarded by analysisFrames(); do not filter by clock anchor, whose
        // epoch can differ from frame presentation times and drop everything.
        // A red-dominant, illuminated ROI is a contact heuristic, not a
        // validated classifier. Aggregate only channel statistics on-device.
        let contact = sum > count * 40 && Double(sum) > 1.25 * Double(max(green, blue))
        lastFrameReceivedAt = ProcessInfo.processInfo.systemUptime
        frames.append(PPGCameraFrame(timestamp: timestamp,
                                     redLevel: Double(sum) / Double(255 * count),
                                     clippedFraction: Double(clipped) / Double(count),
                                     spatialContrast: SIMD2(horizontal, vertical) / 510,
                                     greenLevel: Double(green) / Double(255 * count),
                                     blueLevel: Double(blue) / Double(255 * count),
                                     contact: contact))
    }

    private func finish(_ message: String, stage: Stage = .failed,
                        waveform: [PPGCameraFrame] = [],
                        estimate: PPGPulseEstimator.Estimate? = nil,
                        window: ClosedRange<Date>? = nil,
                        diagnostics: PPGDiagnostics? = nil,
                        rejectCode: String? = nil,
                        peakCount: Int? = nil,
                        intervalCV: Double? = nil,
                        channel: String? = nil) {
        DispatchQueue.main.async {
            UINotificationFeedbackGenerator()
                .notificationOccurred(stage == .completed ? .success : .error)
        }
        captureID = nil
        clockAnchor = nil
        startedAt = nil
        if let camera, camera.isTorchActive, (try? camera.lockForConfiguration()) != nil {
            camera.torchMode = .off
            camera.unlockForConfiguration()
        }
        teardownSession()
        frames.removeAll()
        publish(Snapshot(stage: stage, message: message,
                         elapsed: stage == .completed ? measurementDuration : 0,
                         waveform: waveform, estimate: estimate, acquisitionWindow: window,
                         diagnostics: diagnostics, rejectCode: rejectCode,
                         torchLevel: torchLevel, peakCount: peakCount,
                         intervalCV: intervalCV, channel: channel))
    }

    private func publish(_ snapshot: Snapshot) {
        DispatchQueue.main.async { self.snapshot = snapshot }
    }

    private func description(for result: PPGCaptureQuality.Result) -> String {
        switch result {
        case .readyForAnalysis: return "帧时序、曝光及信号变化通过初筛。"
        case .invalidFrame: return "画面数据异常，请重新采集。"
        case .insufficientDuration: return "有效采集时间不足，请重试。"
        case .irregularTiming: return "采样不连续，请保持设备静止后重试。"
        case .excessiveClipping: return "画面过亮或过暗，请轻轻调整指尖位置。"
        case .unstableContact: return "指尖区域的亮度变化不一致，请调整覆盖位置并保持静止后重测。"
        case .flatSignal: return "未观察到足够的信号变化，请调整指尖位置。"
        }
    }
}
