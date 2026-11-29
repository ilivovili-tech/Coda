import SwiftUI
import MusicKit

/// A self-contained Apple Music catalog search and playback screen.
/// Playback is app-scoped and does not replace the user's Music app queue.
@MainActor
struct AppleMusicCatalogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var songs: [Song] = []
    @State private var selectedSong: Song?
    @State private var isSearching = false
    @State private var isAuthorized = MusicAuthorization.currentStatus == .authorized
    @State private var canPlayCatalog = false
    @State private var isPlaying = false
    @State private var message: String?
    @State private var searchTask: Task<Void, Never>?

    private let player = ApplicationMusicPlayer.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                if !isAuthorized {
                    emptyState(title: "需要 Apple Music 授权", symbol: "apple.logo", detail: "请先在 Coda 的账号管理中连接 Apple Music。")
                } else {
                    subscriptionNotice
                    if isSearching {
                        ProgressView("正在搜索 Apple Music…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if songs.isEmpty {
                        emptyState(title: "搜索 Apple Music", symbol: "magnifyingglass", detail: "输入歌曲名、歌手名或专辑名开始搜索。")
                    } else {
                        List(songs, id: \.id) { song in
                            songRow(song)
                        }
                        .listStyle(.plain)
                    }
                }
                if let selectedSong {
                    miniPlayer(for: selectedSong)
                }
            }
            .navigationTitle("Apple Music")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                await refreshAccess()
            }
            .onDisappear {
                searchTask?.cancel()
            }
            .alert("Apple Music", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("好", role: .cancel) { message = nil }
            } message: {
                Text(message ?? "")
            }
        }
    }

    private func emptyState(title: String, symbol: String, detail: String) -> some View {\n        VStack(spacing: 12) {\n            Image(systemName: symbol).font(.system(size: 38)).foregroundStyle(.secondary)\n            Text(title).font(.headline)\n            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)\n        }\n        .frame(maxWidth: .infinity, maxHeight: .infinity)\n        .padding(28)\n    }\n\n    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索歌曲、歌手或专辑", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { startSearch() }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    songs = []
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
            }
            Button("搜索") { startSearch() }
                .fontWeight(.semibold)
                .disabled(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearching)
        }
        .padding(12)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 13))
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private var subscriptionNotice: some View {
        if !canPlayCatalog {
            Label(
                "当前 Apple Music 账户可能没有可用订阅；目录浏览是否可用取决于 Apple Music 账户权限。",
                systemImage: "info.circle"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private func songRow(_ song: Song) -> some View {
        Button {
            Task { await play(song) }
        } label: {
            HStack(spacing: 12) {
                if let artwork = song.artwork {
                    ArtworkImage(artwork, width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                } else {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(.quaternary)
                        .frame(width: 54, height: 54)
                        .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(song.artistName + (song.albumTitle.map { " · " + $0 } ?? ""))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if selectedSong?.id == song.id && isPlaying {
                    Image(systemName: "waveform").foregroundStyle(.tint)
                } else {
                    Image(systemName: "play.circle").font(.title2).foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func miniPlayer(for song: Song) -> some View {
        HStack(spacing: 12) {
            if let artwork = song.artwork {
                ArtworkImage(artwork, width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(song.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button {
                Task { await togglePlayback() }
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 40, height: 44)
            }
            Button {
                Task { await skipNext() }
            } label: {
                Image(systemName: "forward.end.fill")
                    .font(.title3)
                    .frame(width: 36, height: 44)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial)
    }

    private func refreshAccess() async {
        isAuthorized = MusicAuthorization.currentStatus == .authorized
        guard isAuthorized else { return }
        do {
            let subscription = try await MusicSubscription.current
            canPlayCatalog = subscription.canPlayCatalogContent
        } catch {
            canPlayCatalog = false
        }
        isPlaying = player.state.playbackStatus == .playing
    }

    private func startSearch() {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task { await search(term) }
    }

    private func search(_ term: String) async {
        isSearching = true
        defer { isSearching = false }
        do {
            var request = MusicCatalogSearchRequest(term: term, types: [Song.self])
            request.limit = 25
            let response = try await request.response()
            try Task.checkCancellation()
            songs = Array(response.songs)
            if songs.isEmpty { message = "没有找到相关歌曲，请尝试其他关键词。" }
        } catch is CancellationError {
            return
        } catch {
            message = "搜索失败：\(error.localizedDescription)"
        }
    }

    private func play(_ song: Song) async {
        guard isAuthorized else {
            message = "请先授权 Apple Music。"
            return
        }
        do {
            let subscription = try await MusicSubscription.current
            guard subscription.canPlayCatalogContent else {
                message = "当前 Apple Music 账户没有完整曲库播放权限。请检查 Apple Music 订阅状态。"
                return
            }
            player.queue = [song]
            try await player.play()
            selectedSong = song
            isPlaying = true
        } catch {
            message = "播放失败：\(error.localizedDescription)"
            isPlaying = false
        }
    }

    private func togglePlayback() async {
        do {
            if isPlaying {
                player.pause()
                isPlaying = false
            } else {
                try await player.play()
                isPlaying = true
            }
        } catch {
            message = "播放控制失败：\(error.localizedDescription)"
        }
    }

    private func skipNext() async {
        do {
            try await player.skipToNextEntry()
            isPlaying = true
        } catch {
            message = "暂时无法切换下一首：\(error.localizedDescription)"
        }
    }
}
