import SwiftUI

// MARK: - SongRow

/// A song in a list: its cover, title, artists and length. A tap plays it.
struct SongRow: View {
    @Environment(YouTubePlayerService.self) private var player

    let song: Song
    /// The song's number in an album, shown in place of the cover.
    var number: Int?
    /// The song's place in a chart, shown before the cover.
    var rank: Int?
    let play: () -> Void

    var body: some View {
        let isCurrent = self.player.currentVideo?.videoId == self.song.videoId
        Button(action: self.play) {
            HStack(spacing: 12) {
                if let number = self.number ?? self.rank {
                    Text(verbatim: "\(number)")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 28)
                }
                if self.number == nil {
                    RemoteImage(url: self.song.thumbnailURL, targetSize: CGSize(width: 48, height: 48))
                        .frame(width: 48, height: 48)
                        .clipShape(.rect(cornerRadius: 6))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(self.song.title)
                        .font(.body)
                        .foregroundStyle(isCurrent ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                        .lineLimit(1)
                    if !self.song.artistsDisplay.isEmpty {
                        Text(self.song.artistsDisplay)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if isCurrent {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor.iterative, isActive: self.player.isPlaying)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                } else if self.song.duration != nil {
                    Text(self.song.durationDisplay)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(.rect)
            .opacity(self.song.isPlayable ? 1 : 0.45)
        }
        .buttonStyle(.pressableRow)
        .disabled(!self.song.isPlayable)
        .contextMenu {
            let video = YouTubeVideo(song: self.song)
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
            if let url = video.shareURL {
                ShareLink(item: url) {
                    Label(String(localized: "Share"), systemImage: "square.and.arrow.up")
                }
            }
        }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

// MARK: - MusicCard

/// An album, playlist or artist as a card: the cover (round for an artist) over its name.
struct MusicCard: View {
    let title: String
    let subtitle: String?
    let imageURL: URL?
    var isRound = false
    var size: CGFloat = 150
    let action: () -> Void

    var body: some View {
        Button(action: self.action) {
            VStack(alignment: self.isRound ? .center : .leading, spacing: 6) {
                RemoteImage(url: self.imageURL, targetSize: CGSize(width: self.size, height: self.size))
                    .frame(width: self.size, height: self.size)
                    .clipShape(self.isRound ? AnyShape(.circle) : AnyShape(.rect(cornerRadius: 10)))
                Text(self.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(self.isRound ? .center : .leading)
                if let subtitle = self.subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(width: self.size, alignment: self.isRound ? .center : .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
    }
}

// MARK: - MusicItemCard

/// Whatever a YouTube Music shelf holds: a song plays, anything else opens its page.
struct MusicItemCard: View {
    @Environment(AppRouter.self) private var router
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let item: HomeSectionItem
    /// The songs of the shelf the card is in, which play on after a tapped song.
    var shelfSongs: [Song] = []

    var body: some View {
        switch self.item {
        case let .song(song):
            MusicCard(title: song.title, subtitle: song.artistsDisplay, imageURL: song.thumbnailURL) {
                let index = self.shelfSongs.firstIndex(of: song) ?? 0
                MusicPlayback.play(
                    self.shelfSongs.isEmpty ? [song] : self.shelfSongs,
                    at: index,
                    player: self.player,
                    auth: self.authService
                )
            }
        case let .album(album):
            MusicCard(title: album.title, subtitle: album.artistsDisplay, imageURL: album.thumbnailURL) {
                self.router.open(.musicPlaylist(id: album.id, title: album.title))
            }
        case let .playlist(playlist):
            if let mood = playlist.resolvedMoodCategoryEndpoint {
                // The parser keeps a mood's color where a playlist has its description.
                MoodCard(title: playlist.title, color: playlist.description.flatMap(Color.init(hex:))) {
                    self.router.open(.musicMood(browseId: mood.browseId, params: mood.params, title: playlist.title))
                }
            } else {
                MusicCard(title: playlist.title, subtitle: playlist.author?.name, imageURL: playlist.thumbnailURL) {
                    self.router.open(.musicPlaylist(id: playlist.id, title: playlist.title))
                }
            }
        case let .artist(artist):
            MusicCard(title: artist.name, subtitle: artist.subtitle, imageURL: artist.thumbnailURL, isRound: true) {
                self.router.open(.musicArtist(id: artist.id, name: artist.name))
            }
        }
    }
}

// MARK: - MoodCard

/// A mood or genre: its name on glass, with YouTube Music's color for it down the leading edge.
struct MoodCard: View {
    let title: String
    let color: Color?
    let action: () -> Void

    var body: some View {
        Button(action: self.action) {
            HStack(spacing: 10) {
                Capsule()
                    .fill(self.color ?? PackageResourceLookup.brandAccent)
                    .frame(width: 4, height: 26)
                    .accessibilityHidden(true)
                Text(self.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(width: 170, height: 54)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 14))
            .contentShape(.rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - MusicShelf

/// A titled row of cards that scrolls sideways.
struct MusicShelf<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(self.title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 14) {
                    self.content()
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - ModeToolbarItem

/// The switch between YouTube and YouTube Music, at the top of every first-level screen. It
/// shows which of the two is on screen; a tap goes to the other.
struct ModeToolbarItem: ToolbarContent {
    @Environment(AppRouter.self) private var router

    @State private var settings = SettingsManager.shared

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                HapticService.toggle()
                let showsMusic = !self.settings.showsMusic
                WindowDissolve.over {
                    self.settings.showsMusic = showsMusic
                    self.router.selectedTab = showsMusic ? .musicHome : .home
                }
            } label: {
                Label(
                    self.settings.showsMusic ? String(localized: "Music") : String(localized: "YouTube"),
                    systemImage: self.settings.showsMusic ? "music.note" : "play.rectangle.fill"
                )
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .barControlGlass(isRound: false)
            }
            .buttonStyle(.plain)
            .accessibilityHint(self.settings.showsMusic ? String(localized: "YouTube") : String(localized: "Music"))
        }
        // Drawn here, at the height of the account picture across the bar (`BarControl`).
        .sharedBackgroundVisibility(.hidden)
    }
}
