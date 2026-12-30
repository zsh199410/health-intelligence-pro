import SwiftUI
import HealthCore

/// Real update center (Build 56): checks the owner's NAS version file,
/// downloads the unsigned IPA and shares it to the user's signing tool.
/// The app never installs, re-signs, or bypasses iOS signing.
///
/// Build 75 线B：进页自动检查一次、上次检查时间可见、下载百分比
/// 与取消、完成显示大小与本机 SHA256 供核对、NAS 更旧如实陈述。
struct UpdateCenterView: View {
    @StateObject private var store = UpdateCenterStore()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HealthCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("当前版本").font(.headline).foregroundStyle(HealthTheme.ink)
                        Text("\(store.installedVersion)（Build \(store.installedBuild)）")
                            .font(.title3.bold()).foregroundStyle(HealthTheme.ink)
                        Text("更新来源：自有 NAS 发布包，与启动弹窗更新同一来源。")
                            .font(.caption).foregroundStyle(HealthTheme.muted)
                        Text(LastCheckedText.text(
                            lastCheckedAt: store.lastCheckedAt, now: Date()))
                            .font(.caption).foregroundStyle(HealthTheme.muted)
                            .accessibilityIdentifier("update-center-last-checked")
                    }
                }
                HealthPrimaryButton(
                    title: store.isChecking ? "正在检查…" : "检查更新",
                    state: store.isChecking ? .loading : .idle,
                    disabled: store.isChecking || store.isDownloading
                ) {
                    store.checkForUpdate()
                }
                .accessibilityIdentifier("update-center-check-button")
                checkStateSection
                Text("本应用不静默安装、不绕过 iOS 签名、不自动重签名。下载后分享到签名工具，由你自行签名安装。")
                    .font(.footnote).foregroundStyle(HealthTheme.muted)
            }.padding(18)
        }
        .background(HealthTheme.canvas.ignoresSafeArea())
        .navigationTitle("检查更新")
        .task {
            // 进页自动检查一次；已检查过则保留结论，不重复请求。
            if case .idle = store.checkState {
                store.checkForUpdate()
            }
        }
    }

    @ViewBuilder
    private var checkStateSection: some View {
        switch store.checkState {
        case .idle:
            Text("点按「检查更新」，查看 NAS 上是否有更新的 Build。")
                .font(.subheadline).foregroundStyle(HealthTheme.muted)
        case .checking:
            HStack(spacing: 10) {
                ProgressView()
                Text("正在检查更新…").font(.subheadline).foregroundStyle(HealthTheme.muted)
            }
        case .upToDate(let version):
            let outcome = UpdateCheckOutcome.classify(
                installedBuild: store.installedBuild, remoteBuild: version.build)
            HealthCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(outcome.title).font(.headline).foregroundStyle(HealthTheme.ink)
                    Text(outcome.detail(installedBuild: store.installedBuild))
                        .font(.subheadline).foregroundStyle(HealthTheme.muted)
                }
            }
        case .updateAvailable(let version):
            HealthCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text("有新版本").font(.headline).foregroundStyle(HealthTheme.ink)
                    Text("Build \(version.build)")
                        .font(.title3.bold()).foregroundStyle(HealthTheme.ink)
                    Text(version.notes).font(.subheadline).foregroundStyle(HealthTheme.ink)
                    downloadSection
                }
            }
        case .failed(let message):
            HealthCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label("检查未完成", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline).foregroundStyle(HealthTheme.coral)
                    Text(message).font(.subheadline).foregroundStyle(HealthTheme.muted)
                    Button("重试") { store.checkForUpdate() }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    @ViewBuilder
    private var downloadSection: some View {
        switch store.downloadState {
        case .idle:
            Button("下载安装包") { store.downloadUpdate() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("update-center-download-button")
        case .downloading(let fraction, let receivedBytes):
            VStack(alignment: .leading, spacing: 10) {
                if let fraction {
                    ProgressView(value: fraction) {
                        Text("下载中 \(Int(fraction * 100))%")
                            .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    }
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("正在下载安装包…已接收 \(StorageSizeText.format(receivedBytes))")
                            .font(.subheadline).foregroundStyle(HealthTheme.muted)
                    }
                }
                Button("取消下载", role: .destructive) { store.cancelDownload() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("update-center-cancel-button")
            }
        case .downloaded(let url, let byteCount, let sha256Hex):
            VStack(alignment: .leading, spacing: 10) {
                Label("下载完成", systemImage: "checkmark.shield.fill")
                    .font(.headline).foregroundStyle(HealthTheme.teal)
                LabeledContent("文件大小", value: StorageSizeText.format(byteCount))
                    .font(.subheadline)
                VStack(alignment: .leading, spacing: 2) {
                    Text("SHA256（本机计算，供与发布记录核对）")
                        .font(.caption).foregroundStyle(HealthTheme.muted)
                    Text(sha256Hex)
                        .font(.caption.monospaced())
                        .foregroundStyle(HealthTheme.ink)
                        .textSelection(.enabled)
                }
                ShareLink(item: url) {
                    Label("分享到签名工具", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
                Text("分享后在签名工具中自行签名安装；本应用不执行安装。")
                    .font(.caption).foregroundStyle(HealthTheme.muted)
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 10) {
                Label("下载失败", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline).foregroundStyle(HealthTheme.coral)
                Text(message).font(.subheadline).foregroundStyle(HealthTheme.muted)
                Button("重新下载") { store.downloadUpdate() }
                    .buttonStyle(.bordered)
            }
        }
    }
}
