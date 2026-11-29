import SwiftUI
import MusicKit

/// Apple Music catalog search and app-scoped playback.
@MainActor
struct AppleMusicCatalogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var songs: [Song] = []
    @State private var albums: [Album] = []
    @State private var artists: [Artist] = []
    @State private var selectedSong: Song?
    @State private var isSearching = false
    @State private var isAuthorized = MusicAuthorization.currentStatus == .authorized
    @State private var canPlayCatalog = false
    @State private var isPlaying = false
    @State private var message: String?
    @State private var searchTask: Task<Void, Never>?
    @State private var activeSearchID = UUID()

    private let player = ApplicationMusicPlayer.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchBar
                if !isAuthorized {
                    emptyState(
                        title: "需要 Apple Music 授权",
                        symbol: "apple.logo",
                        detail: "请先在 Coda 的账号管理中连接 Apple Music。"
                    )
                } else {
                    subscriptionNotice
                    if isSearching {
                        ProgressView("正在搜索 Apple Music…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if songs.isEmpty && albums.isEmpty && artists.isEmpty {
                        emptyState(
                            title: "搜索 Apple Music",
                            symbol: "magnifyingglass",
                            detail: "输入歌曲名、歌手名或专辑名开始搜索。"
                        )
                    } else {
                        List {
                            if !songs.isEmpty {
                                Section("歌曲 · \(songs.count)") {
                                    ForEach(songs, id: \.id) { song in
                                        songRow(song)
                                    }
                                }
                            }
                            if !albums.isEmpty {
                                Section("专辑 · \(albums.count)") {
                                    ForEach(albums, id: \.id) { album in
                                        NavigationLink {
                                            AppleMusicAlbumDetailView(album: album)
                                        } label: {
                                            albumRow(album)
                                        }
                                    }
                                }
                            }
                            if !artists.isEmpty {
                                Section("艺人 · \(artists.count)") {
                                    ForEach(artists, id: \.id) { artist in
                                        NavigationLink {
                                            AppleMusicArtistDetailView(artist: artist)
                                        } label: {
                                            artistRow(artist)
                                        }
                                    }
                                }
                            }
                        }
                        .listStyle(.plain)
                    }
                }

                if let selectedSong {
                    miniPlayer(for: selectedSong)
                }
            }
            .navigationTitle("Apple Music")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                await refreshAccess()
            }
            .onDisappear {
                activeSearchID = UUID()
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

    private func emptyState(title: String, symbol: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 38))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(28)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("搜索歌曲、歌手或专辑", text: $searchText)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                #if os(iOS)
                .submitLabel(.search)
                #endif
                .onSubmit { startSearch() }

            if !searchText.isEmpty {
                Button {
                    searchTask?.cancel()
                    activeSearchID = UUID()
                    searchText = ""
                    songs = []
                    albums = []
                    artists = []
                    isSearching = false
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .accessibilityLabel("清除搜索")
            }

            Button("搜索") { startSearch() }
                .fontWeight(.semibold)
                .disabled(
                    searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || isSearching
                )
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
                "当前账户可能没有 Apple Music 曲库播放权限；请检查订阅状态。",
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
                        .overlay {
                            Image(systemName: "music.note").foregroundStyle(.secondary)
                        }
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
                    Image(systemName: "play.circle")
                        .font(.title2)
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("播放：\(song.title)，\(song.artistName)")
    }


    private func albumRow(_ album: Album) -> some View {
        HStack(spacing: 12) {
            if let artwork = album.artwork {
                ArtworkImage(artwork, width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            } else {
                RoundedRectangle(cornerRadius: 7)
                    .fill(.quaternary)
                    .frame(width: 54, height: 54)
                    .overlay { Image(systemName: "square.stack").foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Text(album.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func artistRow(_ artist: Artist) -> some View {
        HStack(spacing: 12) {
            if let artwork = artist.artwork {
                ArtworkImage(artwork, width: 54, height: 54)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(.quaternary)
                    .frame(width: 54, height: 54)
                    .overlay { Image(systemName: "person.fill").foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(artist.name).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                Text(artist.genreNames?.joined(separator: " · ") ?? "艺人")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }

    private func miniPlayer(for song: Song) -> some View {
        VStack(spacing: 8) {
            if let duration = song.duration, duration.isFinite, duration > 0 {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    VStack(spacing: 3) {
                        Slider(
                            value: Binding(
                                get: {
                                    let time = player.playbackTime
                                    return min(max(time.isFinite ? time : 0, 0), duration)
                                },
                                set: { player.playbackTime = $0 }
                            ),
                            in: 0...duration
                        )
                        .tint(.accentColor)
                        HStack {
                            Text(timeLabel(player.playbackTime))
                            Spacer()
                            let remaining = max(duration - (player.playbackTime.isFinite ? player.playbackTime : 0), 0)
                            Text("-" + timeLabel(remaining))
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 14)
            }

            HStack(spacing: 12) {
                if let artwork = song.artwork {
                    ArtworkImage(artwork, width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(song.artistName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    Task { await togglePlayback() }
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2)
                        .frame(width: 40, height: 44)
                }
                .accessibilityLabel(isPlaying ? "暂停" : "继续播放")

                Button {
                    Task { await skipNext() }
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.title3)
                        .frame(width: 36, height: 44)
                }
                .disabled(songs.count < 2)
                .accessibilityLabel("下一首")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(.ultraThinMaterial)
    }

    private func timeLabel(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let totalSeconds = Int(time)
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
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
        let requestID = UUID()
        activeSearchID = requestID
        searchTask = Task {
            await search(term, requestID: requestID)
        }
    }

    private func search(_ term: String, requestID: UUID) async {
        isSearching = true
        defer {
            if activeSearchID == requestID {
                isSearching = false
            }
        }

        do {
            var request = MusicCatalogSearchRequest(term: term, types: [Song.self, Album.self, Artist.self])
            request.limit = 25
            let response = try await request.response()
            try Task.checkCancellation()
            guard activeSearchID == requestID else { return }

            songs = Array(response.songs)
            albums = Array(response.albums)
            artists = Array(response.artists)
            if songs.isEmpty && albums.isEmpty && artists.isEmpty {
                message = "没有找到相关内容，请尝试其他关键词。"
            }
        } catch is CancellationError {
            return
        } catch {
            guard activeSearchID == requestID else { return }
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
                canPlayCatalog = false
                message = "当前 Apple Music 账户没有曲库播放权限，请检查订阅状态。"
                return
            }
            canPlayCatalog = true

            // Queue the selected result and all following search results so
            // the Next control has real entries to advance to.
            let selectedIndex = songs.firstIndex(where: { $0.id == song.id }) ?? 0
            let queueSongs = Array(songs.dropFirst(selectedIndex))
            player.queue = ApplicationMusicPlayer.Queue(for: queueSongs.isEmpty ? [song] : queueSongs, startingAt: song)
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
        guard songs.count > 1 else { return }
        do {
            try await player.skipToNextEntry()
            isPlaying = true
        } catch {
            message = "暂时无法切换下一首：\(error.localizedDescription)"
        }
    }
}


private struct AppleMusicAlbumDetailView: View {
    let album: Album

    @State private var tracks: [MusicKit.Track] = []
    @State private var isLoadingTracks = false
    @State private var errorMessage: String?
    @State private var isPlayingAlbum = false

    private let player = ApplicationMusicPlayer.shared

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    if let artwork = album.artwork {
                        ArtworkImage(artwork, width: 220, height: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .shadow(radius: 10, y: 4)
                    }
                    Text(album.title)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                    Text(album.artistName)
                        .font(.headline)
                        .foregroundStyle(.secondary)
                    if let date = album.releaseDate {
                        Label(date.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Label("\(album.trackCount) 首曲目", systemImage: "music.note.list")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if !album.genreNames.isEmpty {
                        Text(album.genreNames.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        Task { await playAllTracks() }
                    } label: {
                        Label(isPlayingAlbum ? "正在播放专辑" : "播放整张专辑", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(.tint, in: RoundedRectangle(cornerRadius: 12))
                            .foregroundStyle(.white)
                    }
                    .disabled(tracks.isEmpty || isLoadingTracks)
                    if let url = album.url {
                        Link(destination: url) {
                            Label("在 Apple Music 中打开", systemImage: "apple.logo")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section("专辑曲目") {
                if isLoadingTracks {
                    ProgressView("正在加载曲目…")
                        .frame(maxWidth: .infinity)
                } else if tracks.isEmpty {
                    Text("暂时无法获取专辑曲目。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(tracks, id: \.id) { track in
                        trackRow(track)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("专辑详情")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        .task { await loadTracks() }
        .alert("Apple Music", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func trackRow(_ track: MusicKit.Track) -> some View {
        switch track {
        case .song(let song):
            Button {
                Task { await play(song) }
            } label: {
                HStack(spacing: 12) {
                    Text(song.trackNumber.map { String($0) } ?? "—")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 26, alignment: .trailing)
                    if let artwork = song.artwork {
                        ArtworkImage(artwork, width: 42, height: 42)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(song.artistName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if let duration = song.duration {
                        Text(timeLabel(duration))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "play.circle")
                        .foregroundStyle(.tint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("播放：\(song.title)，\(song.artistName)")
        case .musicVideo(let video):
            HStack {
                Image(systemName: "music.video")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading) {
                    Text(video.title)
                    Text("音乐视频")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let url = video.url {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.square")
                    }
                }
            }
        }
    }

    @MainActor
    private func loadTracks() async {
        guard tracks.isEmpty else { return }
        isLoadingTracks = true
        defer { isLoadingTracks = false }

        do {
            let detailedAlbum = try await album.with(.tracks, preferredSource: .catalog)
            tracks = detailedAlbum.tracks.map { Array($0) } ?? []
        } catch {
            errorMessage = "加载专辑曲目失败：\(error.localizedDescription)"
        }
    }

    @MainActor
    private func playAllTracks() async {
        let songs = tracks.compactMap { track -> Song? in
            if case .song(let song) = track { return song }
            return nil
        }
        guard let firstSong = songs.first else {
            errorMessage = "这张专辑暂时没有可播放的歌曲。"
            return
        }
        await play(firstSong, queue: songs)
    }

    @MainActor
    private func play(_ song: Song, queue: [Song]? = nil) async {
        do {
            let subscription = try await MusicSubscription.current
            guard subscription.canPlayCatalogContent else {
                errorMessage = "当前 Apple Music 账户没有曲库播放权限，请检查订阅状态。"
                return
            }
            let albumSongs = queue ?? tracks.compactMap { track -> Song? in
                if case .song(let item) = track { return item }
                return nil
            }
            let playQueue = albumSongs.isEmpty ? [song] : albumSongs
            player.queue = ApplicationMusicPlayer.Queue(for: playQueue, startingAt: song)
            try await player.play()
            isPlayingAlbum = true
        } catch {
            errorMessage = "播放失败：\(error.localizedDescription)"
            isPlayingAlbum = false
        }
    }

    private func timeLabel(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let seconds = Int(time)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

private struct AppleMusicArtistDetailView: View {
    let artist: Artist

    @State private var topSongs: [Song] = []
    @State private var albums: [Album] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let player = ApplicationMusicPlayer.shared

    var body: some View {
        List {
            Section {
                VStack(spacing: 12) {
                    if let artwork = artist.artwork {
                        ArtworkImage(artwork, width: 190, height: 190)
                            .clipShape(Circle())
                            .shadow(radius: 10, y: 4)
                    }
                    Text(artist.name)
                        .font(.title2.weight(.bold))
                        .multilineTextAlignment(.center)
                    if let genres = artist.genreNames, !genres.isEmpty {
                        Text(genres.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let url = artist.url {
                        Link(destination: url) {
                            Label("在 Apple Music 中打开", systemImage: "apple.logo")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            Section {
                if isLoading {
                    ProgressView("正在加载艺人内容…")
                        .frame(maxWidth: .infinity)
                } else if topSongs.isEmpty {
                    Text("暂时没有可显示的热门歌曲。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(topSongs, id: \.id) { song in
                        Button {
                            Task { await play(song) }
                        } label: {
                            HStack(spacing: 12) {
                                if let artwork = song.artwork {
                                    ArtworkImage(artwork, width: 46, height: 46)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(song.title)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(song.albumTitle ?? song.artistName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "play.circle")
                                    .foregroundStyle(.tint)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } header: {
                HStack {
                    Text("热门歌曲")
                    Spacer()
                    if !topSongs.isEmpty {
                        Button("播放全部") {
                            Task { await playAllTopSongs() }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }

            Section("专辑") {
                if isLoading && albums.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else if albums.isEmpty {
                    Text("暂时没有可显示的专辑。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(albums, id: \.id) { album in
                        NavigationLink {
                            AppleMusicAlbumDetailView(album: album)
                        } label: {
                            HStack(spacing: 12) {
                                if let artwork = album.artwork {
                                    ArtworkImage(artwork, width: 48, height: 48)
                                        .clipShape(RoundedRectangle(cornerRadius: 7))
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(album.title)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text("\(album.releaseDate?.formatted(.dateTime.year()) ?? "专辑") · \(album.trackCount) 首曲目")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("艺人详情")
        #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        .task { await loadArtistContent() }
        .alert("Apple Music", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @MainActor
    private func loadArtistContent() async {
        guard topSongs.isEmpty && albums.isEmpty else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let detailedArtist = try await artist.with(.topSongs, .fullAlbums, preferredSource: .catalog)
            topSongs = detailedArtist.topSongs.map { Array($0) } ?? []
            albums = detailedArtist.fullAlbums.map { Array($0) } ?? []
        } catch {
            errorMessage = "加载艺人内容失败：\(error.localizedDescription)"
        }
    }

    @MainActor
    private func playAllTopSongs() async {
        guard let first = topSongs.first else { return }
        await play(first)
    }

    @MainActor
    private func play(_ song: Song) async {
        do {
            let subscription = try await MusicSubscription.current
            guard subscription.canPlayCatalogContent else {
                errorMessage = "当前 Apple Music 账户没有曲库播放权限，请检查订阅状态。"
                return
            }
            player.queue = ApplicationMusicPlayer.Queue(for: topSongs.isEmpty ? [song] : topSongs, startingAt: song)
            try await player.play()
        } catch {
            errorMessage = "播放失败：\(error.localizedDescription)"
        }
    }
}
