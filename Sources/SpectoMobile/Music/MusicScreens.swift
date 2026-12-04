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

/// One of YouTube Music's shelves.
private struct MusicSectionShelf: View {
    let section: HomeSection

    var body: some View {
        let songs = self.section.items.compactMap { item -> Song? in
            if case let .song(song) = item {
                return song
            }
            return nil
        }
        MusicShelf(title: self.section.title) {
            ForEach(self.section.items) { item in
                MusicItemCard(item: item, shelfSongs: songs)
            }
        }
    }
}

// MARK: - MusicLibraryScreen

/// The account's music: liked songs, playlists, albums and artists.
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
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            if self.searched.isEmpty {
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
        .scrollDismissesKeyboard(.immediately)
        // A second tap on Search in the tab bar: straight to typing.
        .onChange(of: self.router.searchFocusRequests) {
            self.isFocused = true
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

    private func search() async {
        let query = self.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        self.searched = query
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
        }
        .padding(.vertical, 12)
    }
}
