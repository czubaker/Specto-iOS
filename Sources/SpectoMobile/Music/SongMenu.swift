import SwiftUI

// MARK: - SongMenuItems

/// What a long press on a song offers, wherever the song is listed: the Mac's song menu, as far
/// as the phone's one player goes.
struct SongMenuItems: View {
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let song: Song
    /// Opens the account's playlists, to add the song to one.
    let addToPlaylist: () -> Void

    var body: some View {
        let video = YouTubeVideo(song: self.song)
        if self.song.isPlayable {
            if self.player.currentVideo != nil {
                Button(String(localized: "Play Next"), systemImage: "text.line.first.and.arrowtriangle.forward") {
                    MusicPlayback.noteQueued(video)
                    self.player.playNext(video)
                }
                Button(String(localized: "Add to Queue"), systemImage: "text.line.last.and.arrowtriangle.forward") {
                    MusicPlayback.noteQueued(video)
                    self.player.addToQueue(video)
                }
            }
            Button(String(localized: "Start Radio"), systemImage: "dot.radiowaves.left.and.right") {
                MusicPlayback.startRadio(
                    from: self.song,
                    client: self.services.musicClient,
                    player: self.player,
                    auth: self.authService
                )
            }
        }
        if self.authService.hasPersonalAccount {
            Button(String(localized: "Add to Playlist"), systemImage: "text.badge.plus", action: self.addToPlaylist)
        }
        Section {
            if let artist = self.song.artists.first(where: \.hasNavigableId) {
                Button(String(localized: "Go to Artist"), systemImage: "music.microphone") {
                    self.router.open(.musicArtist(id: artist.id, name: artist.name))
                }
            }
            if let album = self.song.album, album.hasNavigableId {
                Button(String(localized: "Go to Album"), systemImage: "square.stack") {
                    self.router.open(.musicPlaylist(id: album.id, title: album.title))
                }
            }
        }
        if let url = video.shareURL {
            Section {
                ShareLink(item: url) {
                    Label(String(localized: "Share"), systemImage: "square.and.arrow.up")
                }
                Button(String(localized: "Copy Link"), systemImage: "link") {
                    UIPasteboard.general.url = url
                    HapticService.toggle()
                }
            }
        }
    }
}

// MARK: - SongMenu

/// The menu of a song on whatever shows it, with the sheet its Add to Playlist opens.
private struct SongMenu: ViewModifier {
    let song: Song

    @State private var showsPlaylists = false

    func body(content: Content) -> some View {
        content
            .contextMenu {
                SongMenuItems(song: self.song) {
                    self.showsPlaylists = true
                }
            }
            .sheet(isPresented: self.$showsPlaylists) {
                // A song is a video, and a YouTube Music playlist a YouTube playlist.
                AddToPlaylistSheet(video: YouTubeVideo(song: self.song))
                    .presentationDetents([.medium, .large])
            }
    }
}

extension View {
    /// A long press offers what can be done with `song`.
    func songMenu(_ song: Song) -> some View {
        self.modifier(SongMenu(song: song))
    }
}
