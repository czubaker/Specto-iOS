import SwiftUI

// MARK: - ChannelScreen

/// A channel: its banner, name and Subscribe button over its tabs of videos, Shorts and playlists.
struct ChannelScreen: View {
    @Environment(AppServices.self) private var services

    let channelId: String
    let name: String?

    @State private var viewModel: YouTubeChannelViewModel?

    var body: some View {
        RefreshableScrollView {
            await self.viewModel?.refresh()
        } content: {
            if let viewModel = self.viewModel {
                if let detail = viewModel.detail {
                    ChannelContent(viewModel: viewModel, detail: detail)
                } else {
                    PageStateView(state: viewModel.loadingState, isEmpty: true) {
                        await viewModel.refresh()
                    } empty: {
                        ContentUnavailableView(String(localized: "Nothing to show"), systemImage: "person.crop.rectangle")
                    }
                }
            }
        }
        .arrives(self.viewModel?.detail != nil)
        .navigationTitle(self.viewModel?.detail?.channel.name ?? self.name ?? String(localized: "Channel"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if self.viewModel == nil {
                self.viewModel = YouTubeChannelViewModel(channelId: self.channelId, client: self.services.youtubeClient)
            }
            // Coming back from a video keeps what is loaded.
            if self.viewModel?.detail == nil {
                await self.viewModel?.load()
            }
            if self.viewModel?.isSubscribed == nil {
                await self.viewModel?.loadSubscription()
            }
        }
    }
}

// MARK: - ChannelContent

private struct ChannelContent: View {
    @Environment(AuthService.self) private var authService

    let viewModel: YouTubeChannelViewModel
    let detail: YouTubeChannelDetail

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            self.header
            if self.listedTabs.count > 1 {
                self.tabPicker
            }
            self.tabContent
        }
        .padding(.bottom, 12)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let banner = self.detail.header.bannerURL {
                Color.clear
                    .aspectRatio(6.2, contentMode: .fit)
                    .overlay {
                        RemoteImage(url: banner)
                    }
                    .clipShape(.rect(cornerRadius: 14))
            }
            HStack(alignment: .center, spacing: 14) {
                ChannelAvatar(url: self.detail.channel.thumbnailURL, size: 72)
                VStack(alignment: .leading, spacing: 3) {
                    Text(self.detail.channel.name)
                        .font(.title2.weight(.bold))
                    if !self.facts.isEmpty {
                        Text(self.facts.joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            if let description = self.detail.header.descriptionPreview, !description.isEmpty {
                Text(description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            if self.authService.hasPersonalAccount, let isSubscribed = self.viewModel.isSubscribed {
                SubscribeButton(isSubscribed: isSubscribed) {
                    await self.viewModel.setSubscribed(!isSubscribed)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// The handle, then what YouTube lists under the name (subscribers, videos), each once.
    private var facts: [String] {
        var seen = Set<String>()
        return ([self.detail.channel.handle] + self.detail.header.metadataParts + [self.detail.channel.subscriberCountText])
            .compactMap(\.self)
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// The tabs this page can show: Home repeats the first page of Videos.
    private var listedTabs: [YouTubeChannelTab] {
        self.detail.tabs.filter { $0.kind != .home }
    }

    private var tabPicker: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(self.listedTabs) { tab in
                    let isSelected = self.selectedTab?.id == tab.id
                    Button(tab.title) {
                        Task { await self.viewModel.select(tab) }
                    }
                    .buttonStyle(.glass)
                    .tint(isSelected ? Color.accentColor : nil)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }

    /// The orders YouTube offers for this tab: Latest, Popular, Oldest.
    private func sortPicker(_ options: [YouTubeChannelSortOption]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    Button(option.title) {
                        guard !option.isSelected else { return }
                        Task { await self.viewModel.selectSort(option) }
                    }
                    .font(.footnote.weight(option.isSelected ? .semibold : .regular))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .foregroundStyle(option.isSelected ? Color(.systemBackground) : .primary)
                    .background(option.isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary), in: .capsule)
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option.isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel(String(localized: "Sort Order"))
    }

    private var selectedTab: YouTubeChannelTab? {
        if let selected = self.viewModel.selectedTab, selected.kind != .home {
            return selected
        }
        return nil
    }

    @ViewBuilder
    private var tabContent: some View {
        if let tab = self.selectedTab {
            if let page = self.viewModel.page(for: tab) {
                if page.sortOptions.count > 1 {
                    self.sortPicker(page.sortOptions)
                }
                if !page.playlists.isEmpty {
                    VStack(spacing: 14) {
                        ForEach(page.playlists) { playlist in
                            PlaylistRow(playlist: playlist)
                        }
                    }
                    .padding(.horizontal, 16)
                }
                let videos = page.videos + page.shorts
                if videos.isEmpty, page.playlists.isEmpty {
                    ContentUnavailableView(String(localized: "No videos"), systemImage: "play.rectangle")
                } else {
                    VideoGrid(videos: videos) {
                        await self.viewModel.loadMore()
                    }
                }
            } else if let error = self.viewModel.tabErrors[tab.params] {
                PageStateView(state: .error(error), isEmpty: true) {
                    await self.viewModel.select(tab)
                } empty: {
                    EmptyView()
                }
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
        } else {
            // Before a tab is picked: what the channel's own first page lists.
            VideoGrid(videos: self.detail.videos)
        }
    }
}

// MARK: - SubscribeButton

/// Subscribe, or Subscribed with a way back.
struct SubscribeButton: View {
    let isSubscribed: Bool
    let toggle: () async -> Void

    @State private var isWorking = false

    var body: some View {
        Button {
            guard !self.isWorking else { return }
            self.isWorking = true
            Task {
                await self.toggle()
                self.isWorking = false
            }
        } label: {
            Text(self.isSubscribed ? String(localized: "Subscribed") : String(localized: "Subscribe"))
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(self.isSubscribed ? SubscribeButtonStyle.subscribed : SubscribeButtonStyle.subscribe)
        .disabled(self.isWorking)
    }
}

// MARK: - SubscribeButtonStyle

/// Prominent glass while it offers to subscribe, plain glass once subscribed.
private enum SubscribeButtonStyle: PrimitiveButtonStyle {
    case subscribe
    case subscribed

    func makeBody(configuration: Configuration) -> some View {
        switch self {
        case .subscribe:
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(.glassProminent)
        case .subscribed:
            Button(role: configuration.role, action: configuration.trigger) { configuration.label }
                .buttonStyle(.glass)
        }
    }
}
