import SwiftUI
import UIKit
import HealthCore

struct RootView: View {
    @EnvironmentObject private var health: HealthViewModel
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @AppStorage("themePreference") private var themePreference: AppThemePreference = .system
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showOnboarding = false
    @State private var selectedTab = 0
    @State private var updateInfo: UpdateInfo?
    @State private var downloadedIPA: URL?
    @State private var pendingShare: URL?
    @State private var updateStatus: String?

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
            if onboardingComplete == false { showOnboarding = true }
            checkForUpdate()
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
        .alert("提示", isPresented: Binding(
            get: { health.message != nil },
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
        URLSession.shared.downloadTask(with: updateRequest("/file?k=" + info.file)) { url, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard let url, error == nil, status == 200 else {
                DispatchQueue.main.async {
                    updateStatus = "下载失败（\(status)），请检查网络后重试"
                }
                return
            }
            let dest = FileManager.default.temporaryDirectory
                .appendingPathComponent(info.file)
            try? FileManager.default.removeItem(at: dest)
            guard (try? FileManager.default.moveItem(at: url, to: dest)) != nil else {
                DispatchQueue.main.async { updateStatus = "保存失败，请重试" }
                return
            }
            DispatchQueue.main.async {
                updateStatus = "下载完成，正在打开分享…"
                pendingShare = dest
                updateInfo = nil
            }
        }.resume()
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
