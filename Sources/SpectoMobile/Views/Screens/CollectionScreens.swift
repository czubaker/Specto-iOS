import SwiftUI

// MARK: - HistoryScreen

/// The account's watch history.
struct HistoryScreen: View {
    @Environment(AppServices.self) private var services

    @State private var viewModel: YouTubeHistoryViewModel?

    var body: some View {
        RefreshableScrollView {
            await self.viewModel?.refresh()
        } content: {
            if let viewModel = self.viewModel {
                LazyVStack(spacing: 20) {
                    if viewModel.videos.isEmpty {
                        PageStateView(state: viewModel.loadingState, isEmpty: true) {
                            await viewModel.refresh()
                        } empty: {
                            ContentUnavailableView(String(localized: "No history"), systemImage: "clock.arrow.circlepath")
                        }
                    } else {
                        VideoGrid(videos: viewModel.videos) {
                            if viewModel.hasMoreVideos {
                                await viewModel.loadMore()
                            }
                        }
                        LoadingMoreFooter(isLoading: viewModel.loadingState == .loadingMore)
                    }
                }
                .padding(.vertical, 12)
                .arrives(!viewModel.videos.isEmpty)
            }
        }
        .navigationTitle(String(localized: "History"))
        .task {
            if self.viewModel == nil {
                self.viewModel = YouTubeHistoryViewModel(client: self.services.youtubeClient)
            }
            await self.viewModel?.load()
        }
    }
}

// MARK: - PlaylistsScreen

/// The account's playlists.
struct PlaylistsScreen: View {
    @Environment(AppServices.self) private var services

    @State private var viewModel: YouTubePlaylistsViewModel?

    var body: some View {
        RefreshableScrollView {
            await self.viewModel?.refresh()
        } content: {
            if let viewModel = self.viewModel {
                LazyVStack(spacing: 14) {
                    if viewModel.playlists.isEmpty {
                        PageStateView(state: viewModel.loadingState, isEmpty: true) {
                            await viewModel.refresh()
                        } empty: {
                            ContentUnavailableView(
                                String(localized: "No playlists"),
                                systemImage: "list.and.film",
                                description: Text(String(localized: "Playlists you create or save appear here."))
                            )
                        }
                    } else {
                        ForEach(viewModel.playlists) { playlist in
                            PlaylistRow(playlist: playlist)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .arrives(!viewModel.playlists.isEmpty)
            }
        }
        .navigationTitle(String(localized: "Playlists"))
        .task {
            if self.viewModel == nil {
                self.viewModel = YouTubePlaylistsViewModel(client: self.services.youtubeClient)
            }
            await self.viewModel?.load()
        }
    }
}

// MARK: - PlaylistScreen

/// One playlist: its videos in order.
struct PlaylistScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService

    let playlistId: String
    let title: String?

    @State private var viewModel: YouTubePlaylistViewModel?

    var body: some View {
        ScrollView {
            if let viewModel = self.viewModel {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if let detail = viewModel.detail, !detail.videos.isEmpty {
                        let details = [detail.playlist.channelName, detail.playlist.videoCountText].compactMap(\.self).joined(separator: " · ")
                        if !details.isEmpty {
                            Text(details)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(detail.videos) { video in
                            VideoRow(video: video)
                        }
                    } else {
                        PageStateView(state: viewModel.loadingState, isEmpty: true) {
                            await viewModel.load()
                        } empty: {
                            ContentUnavailableView(String(localized: "No videos"), systemImage: "list.and.film")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .arrives(viewModel.detail?.videos.isEmpty == false)
            }
        }
        .navigationTitle(self.viewModel?.detail?.playlist.title ?? self.title ?? String(localized: "Playlist"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if self.authService.hasPersonalAccount, let viewModel = self.viewModel, let isSaved = viewModel.detail?.isSavedToLibrary {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.toggleSaved() }
                    } label: {
                        Label(
                            isSaved ? String(localized: "Saved") : String(localized: "Save to Library"),
                            systemImage: isSaved ? "bookmark.fill" : "bookmark"
                        )
                    }
                    .disabled(viewModel.isSaveInFlight)
                }
            }
        }
        .task {
            if self.viewModel == nil {
                self.viewModel = YouTubePlaylistViewModel(playlistId: self.playlistId, client: self.services.youtubeClient)
            }
            // Coming back from a video keeps what is loaded.
            if self.viewModel?.detail == nil {
                await self.viewModel?.load()
            }
        }
    }
}
