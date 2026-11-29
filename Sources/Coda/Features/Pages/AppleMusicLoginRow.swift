import SwiftUI
import MusicKit

/// Native Apple Music authorization. MusicKit presents Apple's own consent sheet;
/// Coda never asks for or stores an Apple ID password.
struct AppleMusicLoginRow: View {
    @State private var status: MusicAuthorization.Status = MusicAuthorization.currentStatus
    @State private var isRequesting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Task { await authorize() }
            } label: {
                Label(
                    isRequesting ? "正在连接 Apple Music…" : (status == .authorized ? "已连接 Apple Music" : "连接 Apple Music"),
                    systemImage: "apple.logo"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .disabled(isRequesting || status == .authorized)

            Text(statusDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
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
            return "访问权限已拒绝。可在 iPhone「设置」中为 Coda 重新开启媒体与 Apple Music 权限。"
        case .restricted:
            return "此设备或账户当前限制了 Apple Music 访问。"
        case .authorized:
            return "已获得 Apple Music 访问授权。播放目录内容仍需有效的 Apple Music 订阅。"
        @unknown default:
            return "Apple Music 授权状态暂不可用。"
        }
    }
}
