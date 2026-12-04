import SwiftUI

// MARK: - HomeScreen

/// Home: YouTube's recommendations, with Continue Watching and the other shelves on top.
struct HomeScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService

    @State private var viewModel: YouTubeHomeViewModel?
    /// What was on screen when a pull to refresh began, shown until the new feed is in.
    @State private var beforeRefresh: HomeSnapshot?

    var body: some View {
        RefreshableScrollView {
            await self.refresh()
        } content: {
            if let viewModel = self.viewModel {
                HomeContent(viewModel: viewModel, beforeRefresh: self.beforeRefresh)
            }
        }
        .navigationTitle(String(localized: "Home"))
        .toolbar {
            ModeToolbarItem()
            AccountToolbarItem()
        }
        .task(id: self.authService.state.isInitializing) {
            if self.viewModel == nil {
                self.viewModel = YouTubeHomeViewModel(client: self.services.youtubeClient)
            }
            // Asked before the saved sign-in has been read, YouTube answers as to a stranger,
            // with no feed. Continue Watching, asked for a moment later and by then signed in,
            // was all the page had after a cold launch.
            guard !self.authService.state.isInitializing else { return }
            await self.viewModel?.load()
        }
    }

    private func refresh() async {
        guard let viewModel = self.viewModel, !self.authService.state.isInitializing else { return }
        // A refresh empties the feed before it loads the new one. The old feed stays up
        // meanwhile, in place of an empty page.
        self.beforeRefresh = HomeSnapshot(sections: viewModel.sections, videos: viewModel.videos)
        await viewModel.refresh()
        self.beforeRefresh = nil
    }
}

// MARK: - HomeSnapshot

/// A feed as it was on screen.
struct HomeSnapshot {
    let sections: [YouTubeHomeSection]
    let videos: [YouTubeVideo]

    var isEmpty: Bool {
        self.sections.isEmpty && self.videos.isEmpty
    }
}

// MARK: - HomeContent

private struct HomeContent: View {
    @Environment(AuthService.self) private var authService

    let viewModel: YouTubeHomeViewModel
    let beforeRefresh: HomeSnapshot?

    var body: some View {
        let isLoadedEmpty = self.viewModel.videos.isEmpty && self.viewModel.sections.isEmpty
        // While a refresh has the feed empty, what was there before stands in for it.
        let standIn = isLoadedEmpty ? self.beforeRefresh.flatMap { $0.isEmpty ? nil : $0 } : nil
        let sections = standIn?.sections ?? self.viewModel.sections
        let videos = standIn?.videos ?? self.viewModel.videos
        LazyVStack(alignment: .leading, spacing: 28) {
            if isLoadedEmpty, standIn == nil {
                PageStateView(state: self.viewModel.loadingState, isEmpty: true) {
                    await self.viewModel.refresh()
                } empty: {
                    self.emptyView
                }
            } else {
                ForEach(sections) { section in
                    VideoShelf(title: section.title, videos: section.videos)
                }
                VideoGrid(videos: videos) {
                    if self.viewModel.hasMoreVideos {
                        await self.viewModel.loadMore()
                    }
                }
                LoadingMoreFooter(isLoading: self.viewModel.loadingState == .loadingMore)
            }
        }
        .padding(.vertical, 12)
        .arrives(!isLoadedEmpty || standIn != nil)
    }

    @ViewBuilder
    private var emptyView: some View {
        if self.authService.hasPersonalAccount {
            ContentUnavailableView(
                String(localized: "Nothing to show"),
                systemImage: "play.rectangle",
                description: Text(String(localized: "Find videos, channels, and playlists."))
            )
        } else {
            // Signed out, YouTube recommends nothing until there is watch history.
            SignInPrompt(message: String(localized: "Sign in for your library"))
        }
    }
}
