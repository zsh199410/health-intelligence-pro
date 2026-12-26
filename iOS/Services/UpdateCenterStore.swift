import Foundation
import Combine
import HealthCore

/// Real update check against the owner's NAS version file (Build 56),
/// reusing the same endpoint and report key as the launch popup in
/// RootView. Downloads the unsigned IPA and hands it to the system share
/// sheet for the user's signing tool; never installs or re-signs.
///
/// Build 75 线B 更新体验深化：
/// - 下载带百分比进度（此前更新中心只有转圈，启动弹窗早已有百分比）；
/// - 可取消下载，取消不报失败；
/// - 下载完成显示文件大小与本机计算的 SHA256 供与发布记录核对。
///   NAS 的 version.json 不含校验值，因此只陈述「本机计算值」，
///   不再把仅 HTTP 200 的状态命名为 verified；
/// - 结论走 Core 三分（更新/相同/更旧），NAS 更旧不再写「一致」；
/// - 重新检查不丢已下载文件，除非 NAS 上换了更新的 Build。
@MainActor
final class UpdateCenterStore: ObservableObject {
    enum CheckState: Equatable {
        case idle
        case checking
        case upToDate(NASUpdateVersion)
        case updateAvailable(NASUpdateVersion)
        case failed(String)
    }

    enum DownloadState: Equatable {
        case idle
        /// fraction 为 nil 表示服务器未给总大小，只显示已下载字节。
        case downloading(fraction: Double?, receivedBytes: Int64)
        case downloaded(url: URL, byteCount: Int64, sha256Hex: String)
        case failed(String)
    }

    @Published private(set) var checkState: CheckState = .idle
    @Published private(set) var downloadState: DownloadState = .idle
    @Published private(set) var lastCheckedAt: Date?

    private var downloader: UpdateCenterDownloader?

    var installedBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "未知"
    }

    var isChecking: Bool {
        if case .checking = checkState { return true }
        return false
    }

    var isDownloading: Bool {
        if case .downloading = downloadState { return true }
        return false
    }

    private func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://ppg.vip668.xin" + path)!)
        request.setValue("rlQ7G0YNnGVVSgZtbiQ7_wDe_JoWKcCR", forHTTPHeaderField: "X-Report-Key")
        request.timeoutInterval = 30
        return request
    }

    func checkForUpdate() {
        guard !isChecking else { return }
        checkState = .checking
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(
                    for: request("/file?k=version.json"))
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let version = NASUpdateVersion.decode(data) else {
                    checkState = .failed("更新服务器返回异常，请稍后再试。")
                    return
                }
                lastCheckedAt = Date()
                switch UpdateCheckOutcome.classify(
                    installedBuild: installedBuild, remoteBuild: version.build) {
                case .updateAvailable:
                    // NAS 换了更新的 Build 时，旧下载文件已过期，作废重下；
                    // 同一 Build 的已下载文件保留，不让用户白下一次。
                    if case .downloaded(let url, _, _) = downloadState,
                       url.lastPathComponent != version.file {
                        downloadState = .idle
                    }
                    checkState = .updateAvailable(version)
                case .sameBuild, .remoteOlder:
                    checkState = .upToDate(version)
                }
            } catch {
                checkState = .failed("检查失败：\(error.localizedDescription)")
            }
        }
    }

    func downloadUpdate() {
        guard case .updateAvailable(let version) = checkState, !isDownloading else { return }
        downloadState = .downloading(fraction: nil, receivedBytes: 0)
        let downloader = UpdateCenterDownloader()
        self.downloader = downloader
        downloader.onProgress = { [weak self] fraction, received in
            Task { @MainActor in
                guard let self, self.isDownloading else { return }
                self.downloadState = .downloading(fraction: fraction, receivedBytes: received)
            }
        }
        downloader.onFinish = { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.downloader = nil
                switch result {
                case .cancelled:
                    self.downloadState = .idle
                case .failed(let message):
                    self.downloadState = .failed(message)
                case .downloaded(let tempURL, let status):
                    self.finishDownload(tempURL: tempURL, status: status, version: version)
                }
            }
        }
        downloader.start(request: request("/file?k=" + version.file))
    }

    func cancelDownload() {
        downloader?.cancel()
    }

    private func finishDownload(tempURL: URL, status: Int, version: NASUpdateVersion) {
        guard status == 200 else {
            try? FileManager.default.removeItem(at: tempURL)
            downloadState = .failed("下载失败，服务器返回异常（\(status)）。")
            return
        }
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent(version.file)
        do {
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.moveItem(at: tempURL, to: destination)
            let data = try Data(contentsOf: destination)
            downloadState = .downloaded(
                url: destination,
                byteCount: Int64(data.count),
                sha256Hex: UpdateIntegrity.sha256Hex(of: data))
        } catch {
            downloadState = .failed("下载保存失败：\(error.localizedDescription)")
        }
    }
}

/// 带进度回调的下载器（与 RootView 启动弹窗同口径，但独立实现，
/// 避免跨文件耦合；取消与失败严格分开）。
private final class UpdateCenterDownloader: NSObject, URLSessionDownloadDelegate {
    enum Result {
        case downloaded(URL, Int)
        case cancelled
        case failed(String)
    }

    var onProgress: ((Double?, Int64) -> Void)?
    var onFinish: ((Result) -> Void)?
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var finished = false

    func start(request: URLRequest) {
        let session = URLSession(
            configuration: .default, delegate: self, delegateQueue: nil)
        self.session = session
        let task = session.downloadTask(with: request)
        self.task = task
        task.resume()
    }

    func cancel() {
        task?.cancel()
    }

    private func finish(_ result: Result) {
        guard !finished else { return }
        finished = true
        onFinish?(result)
        session?.finishTasksAndInvalidate()
        session = nil
        task = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        let fraction = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : nil
        onProgress?(fraction, totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        // 临时文件在回调返回后即被系统删除，先复制出来再上报。
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("update-download-\(UUID().uuidString).ipa")
        do {
            try FileManager.default.copyItem(at: location, to: copy)
            finish(.downloaded(copy, status))
        } catch {
            finish(.failed("下载保存失败：\(error.localizedDescription)"))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        guard let error else { return }
        if (error as NSError).code == NSURLErrorCancelled {
            finish(.cancelled)
        } else {
            finish(.failed("下载失败：\(error.localizedDescription)"))
        }
    }
}
