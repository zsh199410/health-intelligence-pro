import Foundation
import Combine
import HealthCore

/// Real update check against the owner's NAS version file (Build 56),
/// reusing the same endpoint and report key as the launch popup in
/// RootView. Downloads the unsigned IPA and hands it to the system share
/// sheet for the user's signing tool; never installs or re-signs.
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
        case downloading
        case verified(URL)
        case failed(String)
    }

    @Published private(set) var checkState: CheckState = .idle
    @Published private(set) var downloadState: DownloadState = .idle
    @Published private(set) var lastCheckedAt: Date?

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

    private func request(_ path: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://ppg.vip668.xin" + path)!)
        request.setValue("rlQ7G0YNnGVVSgZtbiQ7_wDe_JoWKcCR", forHTTPHeaderField: "X-Report-Key")
        request.timeoutInterval = 30
        return request
    }

    func checkForUpdate() {
        guard !isChecking else { return }
        checkState = .checking
        downloadState = .idle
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
                checkState = version.isNewer(thanInstalledBuild: installedBuild)
                    ? .updateAvailable(version) : .upToDate(version)
            } catch {
                checkState = .failed("检查失败：\(error.localizedDescription)")
            }
        }
    }

    func downloadUpdate() {
        guard case .updateAvailable(let version) = checkState else { return }
        downloadState = .downloading
        Task {
            do {
                let (tempURL, response) = try await URLSession.shared.download(
                    for: request("/file?k=" + version.file))
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    downloadState = .failed("下载失败，服务器返回异常。")
                    return
                }
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent(version.file)
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.moveItem(at: tempURL, to: destination)
                downloadState = .verified(destination)
            } catch {
                downloadState = .failed("下载失败：\(error.localizedDescription)")
            }
        }
    }
}
