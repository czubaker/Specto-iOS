import SwiftUI

// MARK: - WatchActions

/// What can be done with the video, in a row of symbols on glass, without words: Like and
/// Dislike as one control, then Share, Watch Later, Add to Playlist, Lyrics, and the music
/// player's page. A symbol that is on is filled and takes the app's color.
struct WatchActions: View {
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let video: YouTubeVideo
    let isCurrent: Bool

    @State private var showsPlaylists = false
    @State private var showsLyrics = false

    var body: some View {
        // Sideways, for a screen too narrow for all of them, or for larger text.
        ScrollView(.horizontal) {
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    if self.canChangeAccount {
                        self.rating
                    }
                    if let url = self.video.shareURL {
                        ShareLink(item: url) {
                            WatchActionSymbol(systemImage: "square.and.arrow.up")
                                .watchActionGlass(in: .circle)
                        }
                        .accessibilityLabel(String(localized: "Share"))
                    }
                    if self.canChangeAccount {
                        let isSaved = self.player.isInWatchLater
                        Button {
                            Task { await self.player.toggleWatchLater() }
                        } label: {
                            WatchActionSymbol(systemImage: isSaved ? "clock.badge.checkmark.fill" : "clock", isOn: isSaved)
                                .watchActionGlass(in: .circle)
                        }
                        .accessibilityLabel(String(localized: "Watch Later"))
                        .accessibilityAddTraits(isSaved ? .isSelected : [])
                    }
                    if self.authService.hasPersonalAccount {
                        Button {
                            self.showsPlaylists = true
                        } label: {
                            WatchActionSymbol(systemImage: "text.badge.plus")
                                .watchActionGlass(in: .circle)
                        }
                        .accessibilityLabel(String(localized: "Add to Playlist"))
                    }
                    // A live video has no lyrics to follow.
                    if self.isCurrent, !self.video.isLive {
                        Button {
                            self.showsLyrics = true
                        } label: {
                            WatchActionSymbol(systemImage: "quote.bubble")
                                .watchActionGlass(in: .circle)
                        }
                        .accessibilityLabel(String(localized: "Lyrics"))
                    }
                    // The same thing on the music player's page: its cover and the big buttons.
                    Button {
                        HapticService.toggle()
                        PlayerPageChoice.shared.pick(.music)
                    } label: {
                        WatchActionSymbol(systemImage: "music.note")
                            .watchActionGlass(in: .circle)
                    }
                    .accessibilityLabel(String(localized: "Music"))
                }
                .buttonStyle(.plain)
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .animation(.snappy(duration: 0.25), value: self.canChangeAccount)
        .sheet(isPresented: self.$showsPlaylists) {
            AddToPlaylistSheet(video: self.video)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: self.$showsLyrics) {
            LyricsSheet(video: self.video)
                .presentationDetents([.medium, .large])
        }
    }

    /// The rating and Watch Later are the player's to change, and it holds this page's video.
    private var canChangeAccount: Bool {
        self.authService.hasPersonalAccount && self.isCurrent
    }

    /// Like and Dislike on one piece of glass, a hairline between them: one of them at most is on.
    private var rating: some View {
        let rating = self.player.currentRating
        return HStack(spacing: 0) {
            Button {
                Task { await self.player.toggleLike() }
            } label: {
                WatchActionSymbol(systemImage: rating == .like ? "hand.thumbsup.fill" : "hand.thumbsup", isOn: rating == .like)
                    .contentShape(.rect)
            }
            .accessibilityLabel(String(localized: "Like"))
            .accessibilityAddTraits(rating == .like ? .isSelected : [])
            Rectangle()
                .fill(.separator)
                .frame(width: 1, height: 20)
                .accessibilityHidden(true)
            Button {
                Task { await self.player.toggleDislike() }
            } label: {
                WatchActionSymbol(
                    systemImage: rating == .dislike ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                    isOn: rating == .dislike
                )
                .contentShape(.rect)
            }
            .accessibilityLabel(String(localized: "Dislike"))
            .accessibilityAddTraits(rating == .dislike ? .isSelected : [])
        }
        .watchActionGlass(in: .capsule)
    }
}

// MARK: - WatchActionSymbol

/// One action's symbol, in the square every action of the row has: 44 points at the usual text
/// size, and larger with larger text, as the words were that stood here.
private struct WatchActionSymbol: View {
    let systemImage: String
    var isOn = false

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 44

    var body: some View {
        Image(systemName: self.systemImage)
            .font(.body.weight(.medium))
            .foregroundStyle(self.isOn ? AnyShapeStyle(PackageResourceLookup.brandAccent) : AnyShapeStyle(.primary))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: self.size, height: self.size)
    }
}

private extension View {
    /// The glass under an action, or under two that are one control.
    func watchActionGlass(in shape: some Shape) -> some View {
        self
            .glassEffect(.regular.interactive(), in: shape)
            .contentShape(shape)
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
