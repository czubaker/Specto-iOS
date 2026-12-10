import SwiftUI

// MARK: - ChannelScreen

/// A channel: its banner, name and Subscribe button over its tabs of videos, Shorts and playlists.
struct ChannelScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService

    let channelId: String
    let name: String?

    @State private var viewModel: YouTubeChannelViewModel?
    /// What the subscription was last read for: coming back to the page asks nothing again.
    @State private var readSubscriptionKey: SubscriptionKey?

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
        }
        // Whether the account follows the channel, and its bell: read once the page is in, and
        // again after any change to the subscription, made here or on a video's page. YouTube
        // starts a channel subscribed to anew at its own bell.
        .task(id: self.subscriptionKey) {
            guard let key = self.subscriptionKey, key.hasPersonalAccount, key.loadCount > 0,
                  key != self.readSubscriptionKey
            else { return }
            await self.viewModel?.loadSubscription()
            if !Task.isCancelled {
                self.readSubscriptionKey = key
            }
        }
    }

    private var subscriptionKey: SubscriptionKey? {
        guard let viewModel = self.viewModel else { return nil }
        return SubscriptionKey(
            hasPersonalAccount: self.authService.hasPersonalAccount,
            loadCount: viewModel.loadCount,
            changeCount: YouTubeChannelSubscriptions.shared.changeCounts[viewModel.channelId, default: 0]
        )
    }

    private struct SubscriptionKey: Hashable {
        let hasPersonalAccount: Bool
        let loadCount: Int
        let changeCount: Int
    }
}

// MARK: - ChannelContent

private struct ChannelContent: View {
    @Environment(AuthService.self) private var authService

    let viewModel: YouTubeChannelViewModel
    let detail: YouTubeChannelDetail

    @State private var showsAbout = false

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            self.header
            if self.listedTabs.count > 1 {
                self.tabPicker
            }
            self.tabContent
        }
        .padding(.bottom, 12)
        .sheet(isPresented: self.$showsAbout) {
            ChannelAboutSheet(viewModel: self.viewModel, detail: self.detail)
                .presentationDetents([.medium, .large])
        }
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
            self.descriptionLine
            self.linksLine
            if self.authService.hasPersonalAccount, let isSubscribed = self.viewModel.isSubscribed {
                HStack(spacing: 8) {
                    SubscribeButton(isSubscribed: isSubscribed) {
                        await self.viewModel.setSubscribed(!isSubscribed)
                    }
                    if let preference = self.viewModel.notificationPreference {
                        ChannelNotificationsMenu(preference: preference) { option in
                            HapticService.toggle()
                            Task { await self.viewModel.setNotificationPreference(option) }
                        }
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                }
                .animation(.snappy(duration: 0.25), value: self.viewModel.notificationPreference != nil)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// The description's first lines. Where YouTube has an About panel for the channel, they
    /// open it, with YouTube's own "more" after them.
    @ViewBuilder
    private var descriptionLine: some View {
        let header = self.detail.header
        if let text = header.descriptionPreview ?? self.detail.channel.descriptionSnippet, !text.isEmpty {
            if header.aboutContinuation != nil {
                Button {
                    self.showsAbout = true
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(self.moreText)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                    }
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressableRow)
                .accessibilityLabel(String(localized: "About"))
                .accessibilityValue(text)
            } else {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
    }

    /// "more" from YouTube's "...more", without the dots.
    private var moreText: String {
        let trimmed = self.detail.header.descriptionMoreText?
            .trimmingCharacters(in: CharacterSet(charactersIn: ".…").union(.whitespaces))
        guard let trimmed, !trimmed.isEmpty else { return String(localized: "More") }
        return trimmed
    }

    /// The channel's first link, and "and 7 more links", which opens the About panel.
    @ViewBuilder
    private var linksLine: some View {
        let header = self.detail.header
        if let link = header.primaryLink {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Image(systemName: "link")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Link(destination: link.url) {
                    Text(link.title)
                        .lineLimit(1)
                }
                .tint(PackageResourceLookup.brandAccent)
                if let more = header.moreLinksText, header.aboutContinuation != nil {
                    Button(more) {
                        self.showsAbout = true
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }
            .font(.footnote)
        }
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

    /// The tab's sorts and filters, as YouTube lays them out: a chip for each sort, or, on a
    /// channel that offers filters, the sorts in one drop-down chip with the filters beside it.
    private func chips(for page: YouTubeChannelTabPage) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if page.filterOptions.isEmpty {
                    ForEach(page.sortOptions) { option in
                        Chip(title: option.title, isSelected: option.isSelected) {
                            Task { await self.viewModel.selectSort(option) }
                        }
                    }
                } else {
                    if page.sortOptions.count > 1 {
                        self.sortMenu(page.sortOptions)
                    }
                    ForEach(page.filterOptions) { option in
                        Chip(title: option.title, isSelected: option.isSelected) {
                            Task { await self.viewModel.selectFilter(option) }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        // The chips reach to 44 points for the finger; the row keeps the height of what shows.
        .padding(.vertical, -Chip.reach)
    }

    /// Latest, Popular, Oldest in a drop-down named after the one in use.
    private func sortMenu(_ options: [YouTubeChannelSortOption]) -> some View {
        let selectedTitle = options.first(where: \.isSelected)?.title ?? options.first?.title ?? ""
        return Menu {
            Picker(String(localized: "Sort Order"), selection: Binding(
                get: { selectedTitle },
                set: { title in
                    guard let option = options.first(where: { $0.title == title }) else { return }
                    Task { await self.viewModel.selectSort(option) }
                }
            )) {
                ForEach(options) { option in
                    Text(option.title).tag(option.title)
                }
            }
        } label: {
            ChipLabel(title: selectedTitle, isSelected: false, opensMenu: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Sort Order"))
        .accessibilityValue(selectedTitle)
    }

    private static let pickAnimation = Animation.smooth(duration: 0.25)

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
                // A sort or filter just picked: its chip is selected already, and what is
                // listed belongs to the pick before it until the new videos come.
                let isApplyingPick = self.viewModel.isApplyingPick(for: tab)
                if page.sortOptions.count > 1 || !page.filterOptions.isEmpty {
                    self.chips(for: page)
                }
                VStack(alignment: .leading, spacing: 18) {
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
                }
                .allowsHitTesting(!isApplyingPick)
                // Only the dimming and the spinner are animated: the videos change at once.
                .animation(Self.pickAnimation) { list in
                    list.opacity(isApplyingPick ? 0.35 : 1)
                }
                .overlay(alignment: .top) {
                    ZStack {
                        if isApplyingPick {
                            ProgressView()
                                .controlSize(.large)
                                .padding(.top, 32)
                                .transition(.opacity)
                        }
                    }
                    .animation(Self.pickAnimation, value: isApplyingPick)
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
