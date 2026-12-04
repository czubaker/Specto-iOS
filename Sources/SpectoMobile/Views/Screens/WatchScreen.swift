import SwiftUI

// MARK: - WatchScreen

/// A video's page: the player at the top edge of the screen, and under it the title, channel,
/// actions, chapters, description, comments and what plays next.
///
/// The page lies over the tabs (`WatchPage`) and has no navigation bar. The player's own Minimize
/// button and a drag down on the video put it away, and the video goes on in the mini player.
struct WatchScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AppRouter.self) private var router
    @Environment(WatchPageDrag.self) private var drag
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let video: YouTubeVideo

    @State private var viewModel: YouTubeWatchViewModel?
    @State private var showsComments = false
    @State private var miniPlayer = MiniPlayerGeometry.shared

    var body: some View {
        GeometryReader { proxy in
            let isWide = self.horizontalSizeClass == .regular && proxy.size.width >= 900
            let sideWidth = isWide ? min(420, proxy.size.width * 0.34) : 0
            let videoWidth = proxy.size.width - sideWidth
            let videoHeight = min(videoWidth * 9 / 16, proxy.size.height * (isWide ? 0.7 : 0.55))
            // The video on its way into the mini player. Its place on the page is known
            // without measuring: the top left corner of the page.
            let morph = MiniPlayerMorph(
                progress: self.drag.progress,
                source: CGRect(origin: proxy.frame(in: .global).origin, size: CGSize(width: videoWidth, height: videoHeight)),
                target: self.miniPlayer.pictureFrame,
                screenHeight: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            )
            Group {
                if isWide {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            self.playerArea(width: videoWidth, height: videoHeight, morph: morph)
                            ScrollView {
                                self.details(isWide: true)
                            }
                            .staysBehind(morph)
                        }
                        ScrollView {
                            VStack(alignment: .leading, spacing: 22) {
                                WatchQueue()
                                self.upNext
                            }
                            .padding(16)
                        }
                        .frame(width: sideWidth)
                        .staysBehind(morph)
                    }
                } else {
                    VStack(spacing: 0) {
                        self.playerArea(width: videoWidth, height: videoHeight, morph: morph)
                        ScrollView {
                            self.details(isWide: false)
                        }
                        .background(alignment: .top) {
                            AmbientGlow(url: self.video.thumbnailURL)
                        }
                        .staysBehind(morph)
                    }
                }
            }
            .background {
                Color(.systemBackground)
                    .ignoresSafeArea()
                    .staysBehind(morph)
            }
            // With no mini player on screen to go into, the page leaves whole.
            .offset(y: morph.slidesWhole ? morph.progress * morph.travel : 0)
        }
        .sheet(isPresented: self.$showsComments) {
            if let viewModel = self.viewModel {
                CommentsSheet(viewModel: viewModel)
                    .presentationDetents([.medium, .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            }
        }
        .task {
            if self.viewModel == nil {
                self.viewModel = YouTubeWatchViewModel(video: self.video, client: self.services.youtubeClient)
            }
            guard let viewModel = self.viewModel else { return }
            // Start the video first; the page's details arrive beside it.
            YouTubeWatchPlaybackLifecycle.presentSurface(
                video: self.video,
                player: self.player,
                usesCookieFreeDataStore: self.authService.shouldUseCookieFreePlaybackDataStore,
                data: viewModel.data
            )
            await viewModel.load()
            guard !Task.isCancelled else { return }
            YouTubeWatchPlaybackLifecycle.synchronizeLoadedData(
                videoId: self.video.videoId,
                player: self.player,
                data: viewModel.data
            )
        }
        // A reload of the video (a new sign-in, an answered cookie question) drops what the
        // player was told about it; tell it again.
        .onChange(of: self.player.chapters.isEmpty) { _, isEmpty in
            guard isEmpty, self.isCurrent, let viewModel = self.viewModel, !viewModel.data.chapters.isEmpty else { return }
            YouTubeWatchPlaybackLifecycle.synchronizeLoadedData(
                videoId: self.video.videoId,
                player: self.player,
                data: viewModel.data
            )
        }
        .onDisappear {
            // Where the video goes when the page does is `WatchPage`'s to say.
            self.viewModel?.cancel()
        }
    }

    private var title: String {
        self.viewModel?.data.videoTitle ?? self.video.title
    }

    /// Whether the player is on this page's video (and not on one a newer page started).
    private var isCurrent: Bool {
        self.player.currentVideo?.videoId == self.video.videoId
    }

    // MARK: Player

    /// The video across `width`, at 16:9 or shorter (with black beside it) where that would be
    /// too tall: a phone held sideways. Put away, it shrinks towards the mini player's picture
    /// and what it leaves behind fades.
    private func playerArea(width: CGFloat, height: CGFloat, morph: MiniPlayerMorph) -> some View {
        ZStack(alignment: .topLeading) {
            // Where the video stands: black up to the top edge, behind the clock, like the
            // video itself. It stays behind when the video goes.
            Color.black
                .ignoresSafeArea(edges: .top)
                .standsUnderVideo(morph)
            VideoPlayerView(video: self.video, isFullScreen: false) {
                self.router.minimizeWatchPage()
            }
            .frame(width: width, height: height)
            .onGeometryChange(for: CGSize.self) { proxy in
                proxy.size
            } action: { size in
                // Not the nothing a page has before it is laid out: the mini player divides by it.
                if size.width > 1, size.height > 1 {
                    self.miniPlayer.videoSize = size
                }
            }
            .roundsIntoMiniPlayer(morph)
            .movesIntoMiniPlayer(morph)
        }
        .frame(width: width, height: height)
        // Over the page's text on its way down.
        .zIndex(1)
        // Anywhere on the video, whatever is drawn over it.
        .contentShape(.rect)
        .dragsWatchPageDown(travel: morph.travel)
    }

    // MARK: Details

    private func details(isWide: Bool) -> some View {
        LazyVStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(self.title)
                    .font(.title3.weight(.semibold))
                    .lineLimit(3)
                let facts = [self.viewModel?.data.viewCountText ?? self.video.viewCountText,
                             self.viewModel?.data.publishedText ?? self.video.publishedText]
                    .compactMap(\.self)
                    .joined(separator: " · ")
                if !facts.isEmpty {
                    Text(facts)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if let viewModel = self.viewModel {
                WatchChannelRow(video: self.video, viewModel: viewModel)
                WatchActions(video: self.video, isCurrent: self.isCurrent)
                if self.isCurrent, !self.player.chapters.isEmpty {
                    WatchChapters()
                }
                if let description = viewModel.data.descriptionText, !description.isEmpty {
                    ExpandableText(title: String(localized: "Description"), text: description)
                }
                if isWide {
                    WatchComments(viewModel: viewModel)
                } else {
                    CommentsTeaser(viewModel: viewModel) {
                        self.showsComments = true
                    }
                    WatchQueue()
                    self.upNext
                }
                if case let .error(error) = viewModel.loadingState {
                    PageStateView(state: .error(error), isEmpty: true) {
                        await viewModel.refresh()
                    } empty: {
                        EmptyView()
                    }
                }
            }
        }
        .padding(16)
        // The channel, the description and what plays next come in as they load, and what is
        // already there makes room for them, in a move.
        .animation(.smooth(duration: 0.3), value: self.viewModel?.loadingState)
    }

    @ViewBuilder
    private var upNext: some View {
        if let videos = self.viewModel?.data.related, !videos.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(String(localized: "Up Next"))
                        .font(.headline)
                    Spacer()
                    AutoplayToggle()
                }
                ForEach(videos) { video in
                    VideoRow(video: video)
                }
            }
        }
    }
}

// MARK: - AmbientGlow

/// The video's colors, blurred, glowing from under the player into the top of the page.
private struct AmbientGlow: View {
    @Environment(\.colorScheme) private var colorScheme

    let url: URL?

    var body: some View {
        RemoteImage(url: self.url, targetSize: CGSize(width: 160, height: 90))
            .frame(height: 280)
            .blur(radius: 60)
            .opacity(self.colorScheme == .dark ? 0.5 : 0.3)
            .mask {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - AutoplayToggle

private struct AutoplayToggle: View {
    @State private var settings = SettingsManager.shared

    var body: some View {
        Toggle(String(localized: "Autoplay"), isOn: self.$settings.youtubeAutoplayEnabled)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .toggleStyle(.switch)
            .controlSize(.small)
            .fixedSize()
    }
}

// MARK: - WatchChannelRow

private struct WatchChannelRow: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthService.self) private var authService

    let video: YouTubeVideo
    let viewModel: YouTubeWatchViewModel

    var body: some View {
        let channel = self.viewModel.data.channel
        HStack(spacing: 12) {
            Button {
                if let channelId = channel?.channelId ?? self.video.channelId {
                    self.router.open(.channel(id: channelId, name: channel?.name ?? self.video.channelName))
                }
            } label: {
                HStack(spacing: 12) {
                    ChannelAvatar(url: channel?.thumbnailURL, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(channel?.name ?? self.video.channelName ?? "")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if let subscribers = channel?.subscriberCountText {
                            Text(subscribers)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 8)
            if self.authService.hasPersonalAccount, channel != nil {
                SubscribeButton(isSubscribed: self.viewModel.isSubscribed) {
                    await self.viewModel.toggleSubscribed()
                }
            }
        }
    }
}

// MARK: - WatchActions

/// Like, Dislike, Share, Watch Later, and Add to Playlist.
private struct WatchActions: View {
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let video: YouTubeVideo
    let isCurrent: Bool

    @State private var showsPlaylists = false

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

// MARK: - WatchChapters

/// The video's chapters in a row; a tap goes to one, and the one playing is marked.
private struct WatchChapters: View {
    @Environment(YouTubePlayerService.self) private var player

    var body: some View {
        let chapters = self.player.chapters
        let current = chapters.last { $0.startTime <= self.player.progress }
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Chapters"))
                .font(.headline)
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(chapters) { chapter in
                            ChapterCard(chapter: chapter, isCurrent: chapter.id == current?.id) {
                                self.player.seek(to: chapter.startTime)
                            }
                            .id(chapter.id)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
                .onChange(of: current?.id) { _, id in
                    guard let id else { return }
                    withAnimation(.snappy) {
                        scroll.scrollTo(id, anchor: .leading)
                    }
                }
            }
        }
    }
}

// MARK: - ChapterCard

private struct ChapterCard: View {
    let chapter: YouTubeChapter
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: self.action) {
            VStack(alignment: .leading, spacing: 6) {
                RemoteImage(url: self.chapter.thumbnailURL, targetSize: CGSize(width: 150, height: 84))
                    .frame(width: 150, height: 84)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(PackageResourceLookup.brandAccent, lineWidth: self.isCurrent ? 2.5 : 0)
                    }
                Text(self.chapter.timeText ?? PlaybackTime.text(self.chapter.startTime))
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(self.isCurrent ? AnyShapeStyle(PackageResourceLookup.brandAccent) : AnyShapeStyle(.secondary))
                Text(self.chapter.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(width: 150, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(self.isCurrent ? .isSelected : [])
    }
}

// MARK: - WatchQueue

/// The videos queued with Play Next and Add to Queue; they play before anything related.
private struct WatchQueue: View {
    @Environment(YouTubePlayerService.self) private var player

    var body: some View {
        if !self.player.videoQueue.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(String(localized: "Queue"))
                        .font(.headline)
                    Spacer()
                    Button(String(localized: "Clear Queue")) {
                        withAnimation(.snappy) {
                            self.player.clearQueue()
                        }
                    }
                    .font(.subheadline)
                }
                ForEach(Array(self.player.videoQueue.enumerated()), id: \.element.id) { index, video in
                    HStack(spacing: 8) {
                        Button {
                            self.player.playFromQueue(at: index)
                        } label: {
                            HStack(alignment: .top, spacing: 12) {
                                VideoThumbnail(video: video, cornerRadius: 10)
                                    .frame(width: 120)
                                VideoCaption(video: video, titleFont: .subheadline.weight(.medium))
                                Spacer(minLength: 0)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Button {
                            withAnimation(.snappy) {
                                self.player.removeFromQueue(atOffsets: IndexSet(integer: index))
                            }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 36, height: 36)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "Remove from Queue"))
                    }
                }
            }
        }
    }
}

// MARK: - ExpandableText

/// A long text that shows its first lines until it is tapped.
private struct ExpandableText: View {
    let title: String
    let text: String

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(self.title)
                .font(.headline)
            // Folded, the whole card is the button that unfolds it, so the text takes no
            // touches of its own; unfolded, it can be selected, and Show Less folds it.
            if self.isExpanded {
                Text(self.text)
                    .font(.subheadline)
                    .textSelection(.enabled)
            } else {
                Text(self.text)
                    .font(.subheadline)
                    .lineLimit(3)
            }
            Button(self.isExpanded ? String(localized: "Show Less") : String(localized: "Show More")) {
                withAnimation(.snappy) {
                    self.isExpanded.toggle()
                }
            }
            .font(.subheadline.weight(.medium))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture {
            guard !self.isExpanded else { return }
            withAnimation(.snappy) {
                self.isExpanded = true
            }
        }
    }
}

// MARK: - CommentsTeaser

/// The first comment, in a card that opens all of them.
private struct CommentsTeaser: View {
    let viewModel: YouTubeWatchViewModel
    let open: () -> Void

    var body: some View {
        Button(action: self.open) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(String(localized: "Comments"))
                        .font(.headline)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if let first = self.viewModel.comments.first {
                    HStack(alignment: .top, spacing: 10) {
                        ChannelAvatar(url: first.authorAvatarURL, size: 26)
                        Text(first.text)
                            .font(.subheadline)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(.secondary)
                    }
                } else if self.viewModel.isLoadingComments {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.pressableRow)
        // The first page of comments loads when the card scrolls into reach.
        .task(id: self.viewModel.data.commentsContinuation) {
            if self.viewModel.comments.isEmpty, self.viewModel.canLoadMoreComments {
                await self.viewModel.loadMoreComments()
            }
        }
    }
}

// MARK: - CommentsSheet

/// All the comments, over the lower half of the page while the video goes on above.
private struct CommentsSheet: View {
    @Environment(\.dismiss) private var dismiss

    let viewModel: YouTubeWatchViewModel

    @State private var draft = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                WatchComments(viewModel: self.viewModel, showsTitle: false) {
                    self.dismiss()
                }
                .padding(16)
            }
            .navigationTitle(String(localized: "Comments"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) {
                        self.dismiss()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if self.viewModel.canComment {
                    self.composer
                }
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField(String(localized: "Add a comment…"), text: self.$draft, axis: .vertical)
                .lineLimit(1 ... 4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
            Button {
                let text = self.draft
                Task {
                    if await self.viewModel.postComment(text: text) {
                        self.draft = ""
                    }
                }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .disabled(self.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || self.viewModel.isPostingComment)
            .accessibilityLabel(String(localized: "Comment"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - WatchComments

private struct WatchComments: View {
    let viewModel: YouTubeWatchViewModel
    var showsTitle = true
    /// Runs before a tap on a commenter opens their channel: the sheet closes itself.
    var beforeNavigating: (() -> Void)?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            if self.showsTitle {
                Text(String(localized: "Comments"))
                    .font(.headline)
            }
            ForEach(self.viewModel.comments) { comment in
                CommentThread(comment: comment, viewModel: self.viewModel, beforeNavigating: self.beforeNavigating)
            }
            if self.viewModel.isLoadingComments {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if self.viewModel.canLoadMoreComments {
                Button(String(localized: "Load More")) {
                    Task { await self.viewModel.loadMoreComments() }
                }
                .buttonStyle(.glass)
                .frame(maxWidth: .infinity)
            }
        }
        .task(id: self.viewModel.data.commentsContinuation) {
            if self.viewModel.comments.isEmpty, self.viewModel.canLoadMoreComments {
                await self.viewModel.loadMoreComments()
            }
        }
    }
}

// MARK: - CommentThread

/// A comment with its like button and, once asked for, its replies.
private struct CommentThread: View {
    @Environment(AuthService.self) private var authService

    let comment: YouTubeComment
    let viewModel: YouTubeWatchViewModel
    var beforeNavigating: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CommentRow(comment: self.comment, beforeNavigating: self.beforeNavigating) {
                self.actions
            }
            if let replies = self.viewModel.repliesByComment[self.comment.id], !replies.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(replies) { reply in
                        CommentRow(comment: reply, beforeNavigating: self.beforeNavigating) {
                            EmptyView()
                        }
                    }
                }
                .padding(.leading, 42)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 16) {
            let isLiked = self.viewModel.likedComments.contains(self.comment.id)
            if self.authService.hasPersonalAccount, self.comment.likeAction != nil {
                Button {
                    Task { await self.viewModel.likeComment(self.comment) }
                } label: {
                    Label(self.comment.likeCountText ?? "", systemImage: isLiked ? "hand.thumbsup.fill" : "hand.thumbsup")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Like"))
            } else if let likes = self.comment.likeCountText, !likes.isEmpty {
                Label(likes, systemImage: "hand.thumbsup")
            }
            if self.comment.repliesContinuation != nil, self.viewModel.repliesByComment[self.comment.id] == nil {
                if self.viewModel.loadingReplies.contains(self.comment.id) {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button {
                        Task { await self.viewModel.loadReplies(for: self.comment) }
                    } label: {
                        Label(String(localized: "Replies"), systemImage: "bubble.left.and.bubble.right")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

// MARK: - CommentRow

private struct CommentRow<Actions: View>: View {
    @Environment(AppRouter.self) private var router

    let comment: YouTubeComment
    var beforeNavigating: (() -> Void)?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if let channelId = self.comment.authorChannelId {
                    self.beforeNavigating?()
                    self.router.open(.channel(id: channelId, name: self.comment.author))
                }
            } label: {
                ChannelAvatar(url: self.comment.authorAvatarURL, size: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(self.comment.author)
            VStack(alignment: .leading, spacing: 4) {
                Text([self.comment.author, self.comment.publishedText].compactMap(\.self).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(self.comment.text)
                    .font(.subheadline)
                    .textSelection(.enabled)
                self.actions()
            }
        }
    }
}
