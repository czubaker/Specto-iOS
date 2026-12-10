import SwiftUI

// MARK: - ShortsScreen

/// Shorts: the short videos YouTube picks, as tall cards. One opens on the video's page like any
/// other video; there is no pager to swipe through them here.
struct ShortsScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService

    /// Whether this is a tab's first screen rather than a page pushed from You.
    var isTab = false

    @State private var viewModel: YouTubeShortsViewModel?

    var body: some View {
        RefreshableScrollView {
            guard !self.authService.state.isInitializing else { return }
            await self.viewModel?.refresh()
        } content: {
            if let viewModel = self.viewModel {
                ShortsContent(viewModel: viewModel)
            }
        }
        .navigationTitle(String(localized: "Shorts"))
        .toolbar {
            if self.isTab {
                ModeToolbarItem()
                AccountToolbarItem()
            }
        }
        .task(id: self.authService.state.isInitializing) {
            if self.viewModel == nil {
                self.viewModel = YouTubeShortsViewModel(client: self.services.youtubeClient)
            }
            // Asked before the saved sign-in has been read, YouTube answers as to a stranger.
            guard !self.authService.state.isInitializing else { return }
            await self.viewModel?.load()
        }
    }
}

// MARK: - ShortsContent

private struct ShortsContent: View {
    let viewModel: YouTubeShortsViewModel

    private static let columns = [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 12, alignment: .top)]

    var body: some View {
        LazyVStack(spacing: 20) {
            if self.viewModel.shorts.isEmpty {
                PageStateView(state: self.viewModel.loadingState, isEmpty: true) {
                    await self.viewModel.refresh()
                } empty: {
                    ContentUnavailableView(
                        String(localized: "No Shorts right now"),
                        systemImage: "rectangle.portrait.on.rectangle.portrait.angled",
                        description: Text("Shorts from your feed appear here.", comment: "Empty Shorts surface description")
                    )
                }
            } else {
                LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 18) {
                    ForEach(self.viewModel.shorts) { short in
                        ShortCard(short: short)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 12)
        .arrives(!self.viewModel.shorts.isEmpty)
    }
}

// MARK: - ShortCard

/// A Short in the grid: its tall still over its title and how often it was watched.
private struct ShortCard: View {
    @Environment(AppRouter.self) private var router

    let short: YouTubeVideo

    var body: some View {
        Button {
            self.router.open(video: self.short)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(9 / 16, contentMode: .fit)
                    .overlay {
                        RemoteImage(url: self.short.thumbnailURL, targetSize: CGSize(width: 240, height: 426))
                    }
                    .clipShape(.rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text(self.short.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let views = self.short.viewCountText, !views.isEmpty {
                        Text(views)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.pressable)
        .contextMenu {
            VideoMenuItems(video: self.short)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
