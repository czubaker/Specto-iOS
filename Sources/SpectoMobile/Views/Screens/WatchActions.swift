import SwiftUI

// MARK: - WatchActions

/// Like, Dislike, Share, Watch Later, and Add to Playlist.
struct WatchActions: View {
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let video: YouTubeVideo
    let isCurrent: Bool

    @State private var showsPlaylists = false
    @State private var showsLyrics = false

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                if self.authService.hasPersonalAccount, self.isCurrent {
                    let rating = self.player.currentRating
                    Button {
                        Task { await self.player.toggleLike() }
                    } label: {
                        Label(String(localized: "Like"), systemImage: rating == .like ? "hand.thumbsup.fill" : "hand.thumbsup")
                    }
                    Button {
                        Task { await self.player.toggleDislike() }
                    } label: {
                        Label(String(localized: "Dislike"), systemImage: rating == .dislike ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            .labelStyle(.iconOnly)
                    }
                }
                if let url = self.video.shareURL {
                    ShareLink(item: url) {
                        Label(String(localized: "Share"), systemImage: "square.and.arrow.up")
                    }
                }
                // The same thing on the music player's page: its cover and the big buttons.
                Button {
                    HapticService.toggle()
                    PlayerPageChoice.shared.pick(.music)
                } label: {
                    Label(String(localized: "Music"), systemImage: "music.note")
                }
                // A live video has no lyrics to follow.
                if self.isCurrent, !self.video.isLive {
                    Button {
                        self.showsLyrics = true
                    } label: {
                        Label(String(localized: "Lyrics"), systemImage: "quote.bubble")
                    }
                }
                if self.authService.hasPersonalAccount, self.isCurrent {
                    Button {
                        Task { await self.player.toggleWatchLater() }
                    } label: {
                        Label(
                            String(localized: "Watch Later"),
                            systemImage: self.player.isInWatchLater ? "clock.badge.checkmark.fill" : "clock"
                        )
                    }
                }
                // The speed is in the player's own menu, under the gear.
                if self.authService.hasPersonalAccount {
                    Button {
                        self.showsPlaylists = true
                    } label: {
                        Label(String(localized: "Add to Playlist"), systemImage: "text.badge.plus")
                    }
                }
            }
            .buttonStyle(.glass)
            .font(.subheadline.weight(.medium))
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .sheet(isPresented: self.$showsPlaylists) {
            AddToPlaylistSheet(video: self.video)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: self.$showsLyrics) {
            LyricsSheet(video: self.video)
                .presentationDetents([.medium, .large])
        }
    }
}

// MARK: - AddToPlaylistSheet

/// The account's playlists, each checked if it holds the video; a tap adds the video to one or
/// takes it out.
struct AddToPlaylistSheet: View {
    @Environment(\.dismiss) private var dismiss

    let video: YouTubeVideo

    @State private var membership = YouTubePlaylistMembership()
    /// Playlists whose change is on its way to YouTube.
    @State private var changing: Set<String> = []

    var body: some View {
        NavigationStack {
            List(self.membership.options ?? []) { playlist in
                Button {
                    Task {
                        self.changing.insert(playlist.id)
                        await self.membership.toggle(playlist, for: self.video)
                        self.changing.remove(playlist.id)
                    }
                } label: {
                    HStack(spacing: 12) {
                        RemoteImage(url: playlist.thumbnailURL, targetSize: CGSize(width: 64, height: 36))
                            .frame(width: 64, height: 36)
                            .clipShape(.rect(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.title)
                                .lineLimit(1)
                            if let subtitle = playlist.subtitle, !subtitle.isEmpty {
                                Text(subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        if self.changing.contains(playlist.id) {
                            ProgressView()
                        } else if playlist.isSelected {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(self.changing.contains(playlist.id))
                .accessibilityAddTraits(playlist.isSelected ? .isSelected : [])
            }
            .overlay {
                if let playlists = self.membership.options {
                    if playlists.isEmpty {
                        ContentUnavailableView(
                            String(localized: "No Playlists"),
                            systemImage: "list.and.film",
                            description: Text(String(localized: "Playlists you create or save appear here."))
                        )
                    }
                } else if self.membership.didFail {
                    ContentUnavailableView {
                        Label(String(localized: "Unable to load playlist"), systemImage: "exclamationmark.triangle")
                    } actions: {
                        Button(String(localized: "Retry Loading Playlists")) {
                            Task { await self.membership.load(for: self.video) }
                        }
                        .buttonStyle(.glassProminent)
                    }
                } else {
                    ProgressView()
                        .controlSize(.large)
                }
            }
            .navigationTitle(String(localized: "Add to Playlist"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) {
                        self.dismiss()
                    }
                }
            }
            .task {
                await self.membership.load(for: self.video)
            }
        }
    }
}
