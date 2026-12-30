import SwiftUI
import UIKit
import HealthCore

struct RootView: View {
    @EnvironmentObject private var health: HealthViewModel
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @AppStorage("themePreference") private var themePreference: AppThemePreference = .system
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Deterministic first presentation: presenting the welcome sheet
    /// from onAppear races the TabView's own appearance (and any alert
    /// raised by launch-time queries); when the presentation is dropped
    /// the sheet never appears and UI tests wait on a missing 跳过
    /// button. Seed the state before the first render instead.
    @State private var showOnboarding: Bool = {
        if ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots") {
            return true
        }
        return UserDefaults.standard.bool(forKey: "onboardingComplete") == false
    }()
    @State private var didCheckForUpdate = false
    @State private var selectedTab = 0
    @State private var updateInfo: UpdateInfo?
    @State private var downloadedIPA: URL?
    @State private var pendingShare: URL?
    @State private var updateStatus: String?
    @State private var downloadProgress: Double?
    @State private var activeDownloader: UpdateDownloader?

    /// UI-test launch arguments win; otherwise the stored preference;
    /// otherwise the system. Changing it never reloads cards or resets
    /// navigation — it only changes the trait the colors resolve against.
    private var resolvedColorScheme: ColorScheme? {
        ThemeResolver.resolvedColorScheme(preference: themePreference)
    }

    /// V3 theme transitions are 180–240ms; Reduce Motion makes them static.
    private var themeAnimation: Animation? {
        if reduceMotion { return nil }
        return .easeInOut(duration: 0.2)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            TodayView(onOpenSleepTab: { selectedTab = 2 })
                .tabItem { Label("今日", systemImage: "square.grid.2x2.fill") }
                .tag(0)
            HeartView().tabItem { Label("心脏", systemImage: "heart.text.square.fill") }.tag(1)
            SleepView().tabItem { Label("睡眠", systemImage: "moon.stars.fill") }.tag(2)
            RecordsView().tabItem { Label("健康库", systemImage: "cross.case.fill") }.tag(3)
            ReportView().tabItem { Label("报告", systemImage: "doc.text.image.fill") }.tag(4)
        }
        .tint(HealthTheme.teal)
        .preferredColorScheme(resolvedColorScheme)
        .dynamicTypeSizeIfPresent(ThemeResolver.forcedDynamicTypeSize)
        .animation(themeAnimation, value: resolvedColorScheme)
        .sheet(isPresented: $showOnboarding) {
            // The sheet is a separate presentation context: environment
            // modifiers on the TabView do not reliably reach it (large
            // text showed 0.06% diff on welcome in #50 while dark mode
            // worked). Apply the forced modes directly to the sheet content.
            WelcomeHealthView()
                .preferredColorScheme(resolvedColorScheme)
                .dynamicTypeSizeIfPresent(ThemeResolver.forcedDynamicTypeSize)
        }
        .onAppear {
            // Screenshot-test hook: reset onboarding so each display mode
            // starts at the welcome screen. Only active when the test
            // passes -resetOnboardingForScreenshots as a launch argument.
            if ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots") {
                onboardingComplete = false
            }
            // showOnboarding is seeded at init; only re-present here if
            // onboarding was reset while the view was already alive.
            if onboardingComplete == false && showOnboarding == false
                && ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots") == false {
                showOnboarding = true
            }
            // Screenshot UI tests must not race the NAS update sheet:
            // two .sheet modifiers on one view present only one, so an
            // update prompt can suppress the welcome sheet the tests
            // drive. Skip the network check under the screenshot hook.
            // onAppear can fire again when the scene returns to the
            // foreground; one update check per launch is enough.
            if ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots") == false
                && didCheckForUpdate == false {
                didCheckForUpdate = true
                checkForUpdate()
            }
        }
        .sheet(item: $updateInfo) { info in
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 4) {
                    Text("发现新版本").font(.headline)
                    Text("最新版本 2.0.0 (\(info.build))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                ScrollView {
                    Text(info.notes)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let updateStatus {
                    Text(updateStatus).font(.footnote).foregroundStyle(.secondary)
                }
                if let downloadProgress {
                    ProgressView(value: downloadProgress) {
                        Text("下载中 \(Int(downloadProgress * 100))%")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Button("稍后再说") { updateInfo = nil }
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("立即更新") { downloadUpdate() }
                        .fontWeight(.semibold)
                }
            }
            .padding(20)
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .onDisappear {
                if let pendingShare {
                    downloadedIPA = pendingShare
                    self.pendingShare = nil
                }
            }
        }
        .sheet(item: $downloadedIPA) { url in
            ShareSheet(items: [url])
        }
        // In screenshot UI tests a launch-time query failure must not
        // raise this alert over the welcome sheet: an alert and a sheet
        // on the same view suppress each other, which is how the
        // screenshot gate lost the welcome screen. Real launches keep
        // the alert exactly as before.
        .alert("提示", isPresented: Binding(
            get: {
                health.message != nil
                    && ProcessInfo.processInfo.arguments.contains("-resetOnboardingForScreenshots") == false
            },
            set: { if $0 == false { health.message = nil } }
        )) {
            Button("好的", role: .cancel) { health.message = nil }
        } message: { Text(health.message ?? "") }
    }
    // MARK: - Owner-requested in-app update check (her NAS receiver)

    struct UpdateInfo: Decodable, Identifiable {
        var id: Int { build }
        let build: Int
        let notes: String
        let file: String
    }

    private func updateRequest(_ path: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://ppg.vip668.xin" + path)!)
        request.setValue("rlQ7G0YNnGVVSgZtbiQ7_wDe_JoWKcCR", forHTTPHeaderField: "X-Report-Key")
        return request
    }

    private func checkForUpdate() {
        let current = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
        URLSession.shared.dataTask(with: updateRequest("/file?k=version.json")) { data, _, _ in
            guard let data,
                  let info = try? JSONDecoder().decode(UpdateInfo.self, from: data),
                  info.build > current else { return }
            DispatchQueue.main.async { updateInfo = info }
        }.resume()
    }

    private func downloadUpdate() {
        guard let info = updateInfo else { return }
        updateStatus = "正在下载安装包…"
        downloadProgress = 0
        let downloader = UpdateDownloader()
        downloader.onProgress = { fraction in
            DispatchQueue.main.async { downloadProgress = fraction }
        }
        downloader.onFinish = { url, status in
            guard let url, status == 200 else {
                DispatchQueue.main.async {
                    downloadProgress = nil
                    updateStatus = "下载失败（\(status)），请检查网络后重试"
                }
                return
            }
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(info.file)
            try? FileManager.default.removeItem(at: dest)
            guard (try? FileManager.default.moveItem(at: url, to: dest)) != nil else {
                DispatchQueue.main.async {
                    downloadProgress = nil
                    updateStatus = "保存失败，请重试"
                }
                return
            }
            DispatchQueue.main.async {
                downloadProgress = 1
                updateStatus = "下载完成，正在打开分享…"
                pendingShare = dest
                updateInfo = nil
            }
        }
        downloader.start(request: updateRequest("/file?k=" + info.file))
        activeDownloader = downloader
    }

}

/// Applies `.dynamicTypeSize` only when a size is forced (screenshot tests).
/// When nil the view is returned unchanged so normal launches keep the
/// user's system text size instead of being pinned to `.large`.
private extension View {
    @ViewBuilder
    func dynamicTypeSizeIfPresent(_ size: DynamicTypeSize?) -> some View {
        if let size {
            self.dynamicTypeSize(size)
        } else {
            self
        }
    }
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Download with progress callbacks for the in-app update sheet.
final class UpdateDownloader: NSObject, URLSessionDownloadDelegate {
    var onProgress: ((Double) -> Void)?
    var onFinish: ((URL?, Int) -> Void)?
    private var session: URLSession?

    func start(request: URLRequest) {
        let config = URLSessionConfiguration.default
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        session?.downloadTask(with: request).resume()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        // The temp file is deleted when this returns; hand over a copy.
        let copy = FileManager.default.temporaryDirectory
            .appendingPathComponent("update-download-\(UUID().uuidString).ipa")
        try? FileManager.default.copyItem(at: location, to: copy)
        onFinish?(copy, status)
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        if error != nil {
            onFinish?(nil, (task.response as? HTTPURLResponse)?.statusCode ?? 0)
            session.finishTasksAndInvalidate()
        }
    }
}
