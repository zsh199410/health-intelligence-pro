import AVFoundation
import Combine
import HealthCore

/// Session, capture state and sample callbacks are confined to one serial queue.
/// Presentation snapshots are published on the main thread.
final class PPGCameraCapture: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let duration: TimeInterval = 12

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
    }

    @Published private(set) var snapshot = Snapshot(stage: .idle, message: "等待开始采集")
    var busy: Bool { snapshot.stage.isBusy }

    private var clockAnchor: (pts: TimeInterval, date: Date)?
    private var startedAt: TimeInterval?
    private var contactFrames = 0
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
            self.contactFrames = 0
            self.frames.removeAll()
            self.clockAnchor = nil
            self.startedAt = nil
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
              camera.hasTorch, camera.isTorchAvailable,
              let input = try? AVCaptureDeviceInput(device: camera) else {
            finish("当前设备无法使用后置相机或补光灯。")
            return
        }

        let session = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        guard session.canAddInput(input) else { finish("无法连接相机输入。"); return }
        session.addInput(input)
        guard session.canAddOutput(output) else { finish("无法读取相机画面。"); return }
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        self.session = session
        self.camera = camera
        self.output = output
        session.startRunning()
        guard session.isRunning else { finish("相机启动失败，请稍后重试。"); return }

        do {
            try camera.lockForConfiguration()
            defer { camera.unlockForConfiguration() }
            try camera.setTorchModeOn(level: 0.1)
        } catch {
            finish("补光灯暂时不可用，请稍后重试。")
            return
        }

        if let clock = session.synchronizationClock {
            let pts = CMClockGetTime(clock).seconds
            if pts.isFinite { clockAnchor = (pts, Date()) }
        }
        startedAt = ProcessInfo.processInfo.systemUptime
        publish(Snapshot(stage: .acquiring, message: "采集中，请保持手指静止。"))
        scheduleTick(id: id)
    }

    /// Monotonic elapsed time is a progress indication, not signal quality.
    /// The timer also checks conditions when no camera frames arrive.
    private func scheduleTick(id: UUID) {
        queue.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.tick(id: id)
        }
    }

    private func tick(id: UUID) {
        guard captureID == id, let startedAt else { return }
        guard ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            finish("设备温度升高，采集已停止。")
            return
        }
        guard session?.isRunning == true, session?.isInterrupted == false else {
            finish("相机采集被中断，请重新测量。")
            return
        }
        let elapsed = max(0, ProcessInfo.processInfo.systemUptime - startedAt)
        if elapsed >= Self.duration {
            complete()
            return
        }

        let visible: [PPGCameraFrame]
        if let timestamp = frames.last?.timestamp {
            visible = Array(frames.filter { timestamp - $0.timestamp <= 4 })
        } else {
            visible = []
        }
        publish(Snapshot(stage: .acquiring, message: "采集中，请保持手指静止。",
                         elapsed: elapsed, waveform: visible))
        scheduleTick(id: id)
    }

    private func complete() {
        let quality = PPGCaptureQuality.assess(frames)
        guard quality == .readyForAnalysis else { finish(description(for: quality)); return }
        guard Double(contactFrames) >= 0.90 * Double(frames.count) else {
            finish("指尖覆盖信号不稳定，请调整位置后重测。")
            return
        }
        guard let estimate = PPGPulseEstimator.estimate(frames) else {
            finish("未提取到足够稳定的脉搏间期，请保持静止后重测。")
            return
        }
        var window: ClosedRange<Date>?
        if let anchor = clockAnchor, let first = frames.first, let last = frames.last {
            let start = anchor.date.addingTimeInterval(first.timestamp - anchor.pts)
            let end = anchor.date.addingTimeInterval(last.timestamp - anchor.pts)
            if end >= start { window = start...end }
        }
        // Capture the whole actual time-stamped window, not the four-second
        // preview. Only an accepted experimental result retains its frames.
        finish("本次信号通过实验初筛。", stage: .completed,
               waveform: frames, estimate: estimate, window: window)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard output === self.output, captureID != nil, let startedAt,
              ProcessInfo.processInfo.systemUptime - startedAt < Self.duration else { return }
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
        for y in stride(from: height / 4, to: height * 3 / 4, by: 8) {
            for x in stride(from: width / 4, to: width * 3 / 4, by: 8) {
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
        // Exclude queued frames that predate the start of illumination when
        // the session clock is available.
        if let anchor = clockAnchor, timestamp < anchor.pts { return }
        // A red-dominant, illuminated ROI is a contact heuristic, not a
        // validated classifier. Aggregate only channel statistics on-device.
        if sum > count * 40 && Double(sum) > 1.25 * Double(max(green, blue)) {
            contactFrames += 1
        }
        frames.append(PPGCameraFrame(timestamp: timestamp,
                                     redLevel: Double(sum) / Double(255 * count),
                                     clippedFraction: Double(clipped) / Double(count),
                                     spatialContrast: SIMD2(horizontal, vertical) / 510))
    }

    private func finish(_ message: String, stage: Stage = .failed,
                        waveform: [PPGCameraFrame] = [],
                        estimate: PPGPulseEstimator.Estimate? = nil,
                        window: ClosedRange<Date>? = nil) {
        captureID = nil
        clockAnchor = nil
        startedAt = nil
        if let camera, camera.isTorchActive, (try? camera.lockForConfiguration()) != nil {
            camera.torchMode = .off
            camera.unlockForConfiguration()
        }
        output?.setSampleBufferDelegate(nil, queue: nil)
        session?.stopRunning()
        session = nil
        output = nil
        camera = nil
        frames.removeAll()
        publish(Snapshot(stage: stage, message: message,
                         elapsed: stage == .completed ? Self.duration : 0,
                         waveform: waveform, estimate: estimate, acquisitionWindow: window))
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
