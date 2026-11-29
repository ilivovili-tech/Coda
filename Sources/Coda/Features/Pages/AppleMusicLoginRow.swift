import SwiftUI
import MusicKit

/// Native Apple Music authorization and entry point to the catalog browser.
struct AppleMusicLoginRow: View {
    @State private var status: MusicAuthorization.Status = MusicAuthorization.currentStatus
    @State private var isRequesting = false
    @State private var showCatalog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                Task { await authorize() }
            } label: {
                Label(
                    isRequesting ? "正在连接 Apple Music…" : (status == .authorized ? "Apple Music 已授权" : "连接 Apple Music"),
                    systemImage: "apple.logo"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(isRequesting || status == .authorized)

            if status == .authorized {
                Button {
                    showCatalog = true
                } label: {
                    Label("浏览与播放 Apple Music", systemImage: "music.note")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            Text(statusDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .sheet(isPresented: $showCatalog) {
            AppleMusicCatalogView()
        }
        .task {
            status = MusicAuthorization.currentStatus
        }
    }

    @MainActor
    private func authorize() async {
        isRequesting = true
        defer { isRequesting = false }
        status = await MusicAuthorization.request()
    }

    private var statusDescription: String {
        switch status {
        case .notDetermined:
            return "使用 Apple 系统授权窗口连接，不需要在 Coda 中输入 Apple ID 密码。"
        case .denied:
            return "访问权限已拒绝。请在 iPhone「设置」中为 Coda 重新开启 Apple Music 权限。"
        case .restricted:
            return "此设备或账户当前限制了 Apple Music 访问。"
        case .authorized:
            return "授权成功。点击下方入口搜索 Apple Music 曲库并播放歌曲。"
        @unknown default:
            return "Apple Music 授权状态暂不可用。"
        }
    }
}
