import SwiftUI

// MARK: - MusicHomeScreen

/// YouTube Music's home: its shelves of songs, albums, playlists and artists.
struct MusicHomeScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService

    @State private var loader = Loader<[HomeSection]>()
    /// The shelves after the first ones, loaded as the page is read to its end.
    @State private var moreSections: [HomeSection] = []
    @State private var hasMore = false
    @State private var isLoadingMore = false
    /// Counts the times the page was loaded anew, so shelves asked for before that are not
    /// added to it.
    @State private var generation = 0

    var body: some View {
        RefreshableScrollView {
            await self.reload()
        } content: {
            let sections = (self.loader.value ?? []) + self.moreSections
            LazyVStack(alignment: .leading, spacing: 28) {
                if sections.isEmpty {
                    PageStateView(state: self.loader.state, isEmpty: true) {
                        await self.reload()
                    } empty: {
                        ContentUnavailableView(String(localized: "Nothing to show"), systemImage: "music.note")
                    }
                } else {
                    MusicBrowseLinks()
                }
                ForEach(sections) { section in
                    MusicSectionShelf(section: section)
                }
                if self.hasMore, !sections.isEmpty {
                    // The end of the page asks for more of it when it comes into sight. On an
                    // iPad the first shelves don't fill the screen: there it asks at once, and
                    // again after each answer for as long as it is still in sight.
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .task(id: sections.count) {
                            await self.loadMore()
                        }
                }
            }
            .padding(.vertical, 12)
            .arrives(!sections.isEmpty)
        }
        .navigationTitle(String(localized: "Music"))
        .toolbar {
            ModeToolbarItem()
            AccountToolbarItem()
        }
        .task(id: self.authService.state.isInitializing) {
            // Asked before the saved sign-in has been read, the home is a stranger's, and it
            // stayed: nothing asks again once there is one (`HomeScreen` has the same wait).
            guard !self.authService.state.isInitializing else { return }
            await self.loader.load {
                try await self.services.musicClient.getHome(forceRefresh: false).sections
            }
            self.hasMore = self.services.musicClient.hasMoreHomeSections
        }
    }

    private func reload() async {
        guard !self.authService.state.isInitializing else { return }
        self.generation += 1
        await self.loader.reload {
            try await self.services.musicClient.getHome(forceRefresh: true).sections
        }
        // The client counts its pages from the start again.
        self.moreSections = []
        self.hasMore = self.services.musicClient.hasMoreHomeSections
    }

    /// Loads the shelves after the ones on the page.
    private func loadMore() async {
        guard self.hasMore, !self.isLoadingMore else { return }
        self.isLoadingMore = true
        defer { self.isLoadingMore = false }
        let client = self.services.musicClient
        let generation = self.generation
        do {
            // An answer without a new shelf leaves the end of the page where it is, with
            // nothing to make it ask again; so the next one is asked for here, a few times.
            for _ in 0 ..< 4 where client.hasMoreHomeSections {
                let answer = try await client.getHomeContinuation() ?? []
                guard generation == self.generation else { return }
                let known = Set(((self.loader.value ?? []) + self.moreSections).map(\.id))
                let fresh = answer.filter { !known.contains($0.id) }
                self.moreSections += fresh
                if !fresh.isEmpty {
                    break
                }
            }
            self.hasMore = client.hasMoreHomeSections
        } catch {
            // Cancelled when the end of the page left the screen: the client keeps its place,
            // and the end asks again when it is back.
            guard !Task.isCancelled, generation == self.generation else { return }
            self.hasMore = false
        }
    }
}

// MARK: - MusicSectionShelf

/// One of YouTube Music's shelves. A chart of songs, on a page that lists charts, is a numbered
/// list, as on the Mac.
struct MusicSectionShelf: View {
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService

    let section: HomeSection
    var listsCharts = false

    var body: some View {
        let songs = self.section.items.compactMap { item -> Song? in
            if case let .song(song) = item {
                return song
            }
            return nil
        }
        if self.listsCharts, self.section.isChart, !songs.isEmpty, songs.count == self.section.items.count {
            VStack(alignment: .leading, spacing: 10) {
                Text(self.section.title)
                    .font(.title3.weight(.semibold))
                LazyVStack(spacing: 12) {
                    ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                        SongRow(song: song, rank: index + 1) {
                            MusicPlayback.play(songs, at: index, player: self.player, auth: self.authService)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        } else {
            MusicShelf(title: self.section.title) {
                ForEach(self.section.items) { item in
                    MusicItemCard(item: item, shelfSongs: songs)
                }
            }
        }
    }
}

// MARK: - MusicLibraryScreen

/// The account's music: liked songs, playlists, albums, artists and podcasts.
struct MusicLibraryScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(AuthService.self) private var authService
    @Environment(AppRouter.self) private var router

    @State private var loader = Loader<PlaylistParser.LibraryContent>()

    var body: some View {
        RefreshableScrollView {
            await self.reload()
        } content: {
            if !self.authService.hasPersonalAccount {
                SignInPrompt(message: String(localized: "Sign in for your library"))
            } else if let library = self.loader.value {
                self.content(library)
            } else {
                PageStateView(state: self.loader.state, isEmpty: true) {
                    await self.reload()
                } empty: {
                    EmptyView()
                }
            }
        }
        .arrives(self.authService.hasPersonalAccount && self.loader.value != nil)
        .navigationTitle(String(localized: "Library"))
        .toolbar {
            ModeToolbarItem()
            AccountToolbarItem()
        }
        .task(id: self.authService.hasPersonalAccount) {
            guard self.authService.hasPersonalAccount else { return }
            await self.loader.load {
                try await self.services.musicClient.getLibraryContent()
            }
        }
    }

    private func content(_ library: PlaylistParser.LibraryContent) -> some View {
        LazyVStack(alignment: .leading, spacing: 28) {
            Button {
                self.router.open(.musicLikedSongs)
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "heart.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(.pink.gradient, in: .rect(cornerRadius: 12))
                    Text(String(localized: "Liked Music"))
                        .font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.pressableRow)

            if !library.playlists.isEmpty {
                MusicShelf(title: String(localized: "Playlists")) {
                    ForEach(library.playlists) { playlist in
                        MusicItemCard(item: .playlist(playlist))
                    }
                }
            }
            if !library.albums.isEmpty {
                MusicShelf(title: String(localized: "Albums")) {
                    ForEach(library.albums) { album in
                        MusicItemCard(item: .album(album))
                    }
                }
            }
            if !library.artists.isEmpty {
                MusicShelf(title: String(localized: "Artists")) {
                    ForEach(library.artists) { artist in
                        MusicItemCard(item: .artist(artist))
                    }
                }
            }
            if !library.podcastShows.isEmpty {
                MusicShelf(title: String(localized: "Podcasts")) {
                    ForEach(library.podcastShows) { show in
                        PodcastItemCard(item: .show(show))
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func reload() async {
        guard self.authService.hasPersonalAccount else { return }
        await self.loader.reload {
            try await self.services.musicClient.getLibraryContent()
        }
    }
}

// MARK: - MusicSearchScreen

/// Search of YouTube Music: songs, albums, artists and playlists for what was typed.
struct MusicSearchScreen: View {
    @Environment(AppServices.self) private var services
    @Environment(YouTubePlayerService.self) private var player
    @Environment(AuthService.self) private var authService
    @Environment(AppRouter.self) private var router

    @State private var query = ""
    @State private var searched = ""
    @State private var loader = Loader<SearchResponse>()
    /// What YouTube Music offers to finish the typing with.
    @State private var suggestions: [SearchSuggestion] = []
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            if self.isFocused, !self.suggestions.isEmpty {
                self.suggestionList
            } else if self.searched.isEmpty {
                ContentUnavailableView(
                    String(localized: "Search"),
                    systemImage: "magnifyingglass",
                    description: Text(String(localized: "Search songs, albums, artists..."))
                )
                .padding(.top, 60)
            } else if let results = self.loader.value {
                self.results(results)
            } else {
                PageStateView(state: self.loader.state, isEmpty: true) {
                    await self.search()
                } empty: {
                    EmptyView()
                }
            }
        }
        .arrives(!self.searched.isEmpty && self.loader.value != nil)
        .animation(.easeOut(duration: 0.2), value: self.isFocused && !self.suggestions.isEmpty)
        .scrollDismissesKeyboard(.immediately)
        // A second tap on Search in the tab bar: straight to typing.
        .onChange(of: self.router.searchFocusRequests) {
            self.isFocused = true
        }
        .task(id: self.query) {
            await self.suggest()
        }
        .safeAreaInset(edge: .top) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField(String(localized: "Search songs, albums, artists..."), text: self.$query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused(self.$isFocused)
                    .onSubmit {
                        Task { await self.search() }
                    }
                if !self.query.isEmpty {
                    Button {
                        self.query = ""
                        self.isFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Clear"))
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .glassEffect(.regular.interactive(), in: .capsule)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
        }
        .navigationTitle(String(localized: "Search"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ModeToolbarItem()
        }
    }

    /// Asks for suggestions once the typing has paused, and not for what was just searched.
    private func suggest() async {
        let typed = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, typed != self.searched else {
            self.suggestions = []
            return
        }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        let found = await (try? self.services.musicClient.getSearchSuggestions(query: typed)) ?? []
        // A search made while YouTube answered does not change the field, so it cancels nothing.
        guard !Task.isCancelled, typed != self.searched else { return }
        self.suggestions = found
    }

    private var suggestionList: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(self.suggestions) { suggestion in
                Button {
                    self.query = suggestion.query
                    Task { await self.search() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text(suggestion.query)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.left")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.pressableRow)
            }
        }
        .padding(.vertical, 4)
        .transition(.opacity)
    }

    private func search() async {
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        self.searched = query
        self.suggestions = []
        self.isFocused = false
        self.loader = Loader()
        await self.loader.load {
            try await self.services.musicClient.search(query: query)
        }
    }

    @ViewBuilder
    private func results(_ results: SearchResponse) -> some View {
        let songs = results.songs + results.videos
        LazyVStack(alignment: .leading, spacing: 26) {
            if results.items.isEmpty {
                ContentUnavailableView.search(text: self.searched)
            }
            if !songs.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "Songs"))
                        .font(.title3.weight(.semibold))
                    ForEach(Array(songs.enumerated()), id: \.offset) { index, song in
                        SongRow(song: song) {
                            MusicPlayback.play(songs, at: index, player: self.player, auth: self.authService)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            if !results.artists.isEmpty {
                MusicShelf(title: String(localized: "Artists")) {
                    ForEach(results.artists) { artist in
                        MusicItemCard(item: .artist(artist))
                    }
                }
            }
            if !results.albums.isEmpty {
                MusicShelf(title: String(localized: "Albums")) {
                    ForEach(results.albums) { album in
                        MusicItemCard(item: .album(album))
                    }
                }
            }
            if !results.playlists.isEmpty {
                MusicShelf(title: String(localized: "Playlists")) {
                    ForEach(results.playlists) { playlist in
                        MusicItemCard(item: .playlist(playlist))
                    }
                }
            }
            if !results.podcastShows.isEmpty {
                MusicShelf(title: String(localized: "Podcasts")) {
                    ForEach(results.podcastShows) { show in
                        PodcastItemCard(item: .show(show))
                    }
                }
            }
            if !results.podcastEpisodes.isEmpty {
                MusicShelf(title: String(localized: "Episodes")) {
                    ForEach(results.podcastEpisodes) { episode in
                        PodcastItemCard(item: .episode(episode))
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }
}
