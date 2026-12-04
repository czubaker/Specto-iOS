import SwiftUI

// MARK: - VideoGrid

/// Videos in a grid that is one column on an iPhone held upright and more on anything wider.
/// Asks for the next page when its last videos scroll into view.
struct VideoGrid: View {
    let videos: [YouTubeVideo]
    var loadMore: (() async -> Void)?

    /// How many videos from the end start loading the next page.
    private static let prefetchDistance = 4

    var body: some View {
        LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 24) {
            ForEach(Array(self.videos.enumerated()), id: \.element.id) { index, video in
                VideoCard(video: video)
                    .task {
                        if index >= self.videos.count - Self.prefetchDistance {
                            await self.loadMore?()
                        }
                    }
            }
        }
        .padding(.horizontal, 16)
    }

    private static let columns = [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 16, alignment: .top)]
}

// MARK: - VideoShelf

/// A titled row of videos that scrolls sideways, such as Continue Watching.
struct VideoShelf: View {
    let title: String
    let videos: [YouTubeVideo]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(self.title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(self.videos) { video in
                        VideoCard(video: video)
                            .frame(width: 250)
                    }
                }
                .padding(.horizontal, 16)
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
        }
    }
}
