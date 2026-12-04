import SwiftUI

// MARK: - MusicPlaylistScreen

/// An album or a playlist of YouTube Music: its cover, Play and Shuffle, and its songs.
struct MusicPlaylistScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let playlistId: String
    let title: String?

    @State private var loader = Loader<PlaylistTracksResponse>()
    @State private var moreSongs: [Song] = []
    @State private var continuation: String?
    @State private var isLoadingMore = false

    var body: some View {
        ScrollView {
            if let response = self.loader.value {
                self.content(response.detail)
            } else {
                PageStateView(state: self.loader.state, isEmpty: true) {
                    await self.reload()
                } empty: {
                    EmptyView()
                }
            }
        }
        .arrives(self.loader.value != nil)
        .navigationTitle(self.loader.value?.detail.title ?? self.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await self.loader.load {
                try await self.services.musicClient.getPlaylist(id: self.playlistId)
            }
            if self.continuation == nil, self.moreSongs.isEmpty {
                self.continuation = self.loader.value?.continuationToken
            }
        }
    }

    private func reload() async {
        self.moreSongs = []
        await self.loader.reload {
            try await self.services.musicClient.getPlaylist(id: self.playlistId)
        }
        self.continuation = self.loader.value?.continuationToken
    }

    private func content(_ detail: PlaylistDetail) -> some View {
        let songs = detail.tracks + self.moreSongs
        return LazyVStack(spacing: 18) {
            MusicHeader(
                title: detail.title,
                subtitle: [detail.author?.name, detail.duration].compactMap(\.self).joined(separator: " · "),
                imageURL: detail.thumbnailURL,
                isRound: false,
                songs: songs
            )
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                    SongRow(song: song, number: detail.isAlbum ? index + 1 : nil) {
                        MusicPlayback.play(songs, at: index, player: self.player, auth: self.authService)
                    }
                }
                if self.continuation != nil {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task {
                            await self.loadMore()
                        }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 12)
    }

    private func loadMore() async {
        guard let token = self.continuation, !self.isLoadingMore else { return }
        self.isLoadingMore = true
        defer { self.isLoadingMore = false }
        do {
            let page = try await self.services.musicClient.getPlaylistContinuation(token: token)
            self.moreSongs += page.tracks
            self.continuation = page.continuationToken
        } catch {
            // Cancelled when the end of the list left the screen (a page opened over it):
            // the songs after it are asked for again when it is back.
            guard !Task.isCancelled else { return }
            self.continuation = nil
        }
    }
}

// MARK: - MusicLikedSongsScreen

struct MusicLikedSongsScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    @State private var loader = Loader<LikedSongsResponse>()

    var body: some View {
        ScrollView {
            if let songs = self.loader.value?.songs {
                LazyVStack(spacing: 18) {
                    MusicHeader(title: String(localized: "Liked Music"), subtitle: "", imageURL: nil, isRound: false, songs: songs)
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                            SongRow(song: song) {
                                MusicPlayback.play(songs, at: index, player: self.player, auth: self.authService)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 12)
            } else {
                PageStateView(state: self.loader.state, isEmpty: true) {
                    await self.loader.reload { try await self.services.musicClient.getLikedSongs() }
                } empty: {
                    EmptyView()
                }
            }
        }
        .arrives(self.loader.value != nil)
        .navigationTitle(String(localized: "Liked Music"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await self.loader.load { try await self.services.musicClient.getLikedSongs() }
        }
    }
}

// MARK: - MusicArtistScreen

/// An artist on YouTube Music: top songs, albums, singles, and similar artists.
struct MusicArtistScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let artistId: String
    let name: String?

    @State private var loader = Loader<ArtistDetail>()

    var body: some View {
        ScrollView {
            if let detail = self.loader.value {
                self.content(detail)
            } else {
                PageStateView(state: self.loader.state, isEmpty: true) {
                    await self.loader.reload { try await self.services.musicClient.getArtist(id: self.artistId) }
                } empty: {
                    EmptyView()
                }
            }
        }
        .arrives(self.loader.value != nil)
        .navigationTitle(self.loader.value?.artist.name ?? self.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await self.loader.load { try await self.services.musicClient.getArtist(id: self.artistId) }
        }
    }

    private func content(_ detail: ArtistDetail) -> some View {
        LazyVStack(alignment: .leading, spacing: 26) {
            MusicHeader(
                title: detail.artist.name,
                subtitle: detail.artist.subtitle ?? "",
                imageURL: detail.thumbnailURL ?? detail.artist.thumbnailURL,
                isRound: true,
                songs: detail.songs
            )
            if !detail.songs.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    Text(detail.songsSectionTitle ?? String(localized: "Top songs"))
                        .font(.title3.weight(.semibold))
                    ForEach(Array(detail.songs.enumerated()), id: \.offset) { index, song in
                        SongRow(song: song) {
                            MusicPlayback.play(detail.songs, at: index, player: self.player, auth: self.authService)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            if !detail.albums.isEmpty {
                MusicShelf(title: String(localized: "Albums")) {
                    ForEach(detail.albums) { album in
                        MusicItemCard(item: .album(album))
                    }
                }
            }
            if !detail.singles.isEmpty {
                MusicShelf(title: String(localized: "Singles & EPs")) {
                    ForEach(detail.singles) { album in
                        MusicItemCard(item: .album(album))
                    }
                }
            }
            if !detail.playlistsByArtist.isEmpty {
                MusicShelf(title: String(localized: "Playlists")) {
                    ForEach(detail.playlistsByArtist) { playlist in
                        MusicItemCard(item: .playlist(playlist))
                    }
                }
            }
            if !detail.relatedArtists.isEmpty {
                MusicShelf(title: String(localized: "Fans might also like")) {
                    ForEach(detail.relatedArtists) { artist in
                        MusicItemCard(item: .artist(artist))
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}

// MARK: - MusicHeader

/// The top of an album, playlist or artist page: the cover, the name, and Play and Shuffle.
private struct MusicHeader: View {
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let title: String
    let subtitle: String
    let imageURL: URL?
    let isRound: Bool
    let songs: [Song]

    var body: some View {
        VStack(spacing: 12) {
            if let imageURL = self.imageURL {
                RemoteImage(url: imageURL, targetSize: CGSize(width: 220, height: 220))
                    .frame(width: 220, height: 220)
                    .clipShape(self.isRound ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 16)))
                    .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
            }
            Text(self.title)
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            if !self.subtitle.isEmpty {
                Text(self.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if !self.songs.isEmpty {
                HStack(spacing: 12) {
                    Button {
                        MusicPlayback.play(self.songs, at: 0, player: self.player, auth: self.authService)
                    } label: {
                        Label(String(localized: "Play"), systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    Button {
                        MusicPlayback.shuffle(self.songs, player: self.player, auth: self.authService)
                    } label: {
                        Label(String(localized: "Shuffle"), systemImage: "shuffle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
                .font(.headline)
                .controlSize(.large)
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
    }
}
