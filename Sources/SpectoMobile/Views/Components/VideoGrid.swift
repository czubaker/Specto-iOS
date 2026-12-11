import SwiftUI

// MARK: - VideoGrid

/// Videos in a grid that is one column on an iPhone held upright and more on anything wider.
/// Asks for the next page when its last videos scroll into view.
struct VideoGrid: View {
    let videos: [YouTubeVideo]
    var loadMore: (() async -> Void)?
    /// Sends "Not interested" and the like for one of the videos, where the page can take it
    /// away. After `loadMore`, which is the one a trailing closure means.
    var sendFeedback: ((YouTubeFeedbackAction, YouTubeVideo) -> Void)?

    /// How many videos from the end start loading the next page.
    private static let prefetchDistance = 4

    var body: some View {
        LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 24) {
            ForEach(Array(self.videos.enumerated()), id: \.element.id) { index, video in
                VideoCard(video: video, sendFeedback: self.sendFeedback.map { send in { send($0, video) } })
                    .task {
                        if index >= self.videos.count - Self.prefetchDistance {
                            self.loadNextPage()
                        }
                    }
            }
        }
        .padding(.horizontal, 16)
    }

    /// Asks for the next page in a task of its own, and not in the card's. A fast flick takes
    /// the card that asked off the screen while the page is still on its way; the request went
    /// with the card, and the list stood at its end until a card came back into sight.
    private func loadNextPage() {
        guard let loadMore = self.loadMore else { return }
        Task { await loadMore() }
    }

    private static let columns = [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 16, alignment: .top)]
}

// MARK: - VideoShelf

/// A titled row of videos that scrolls sideways, such as Continue Watching.
struct VideoShelf: View {
    let title: String
    let videos: [YouTubeVideo]
    var sendFeedback: ((YouTubeFeedbackAction, YouTubeVideo) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(self.title)
                .font(.title3.weight(.semibold))
                .padding(.horizontal, 16)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(self.videos) { video in
                        VideoCard(
                            video: video,
                            sendFeedback: self.sendFeedback.map { send in { send($0, video) } },
                            keepsCaptionHeight: true
                        )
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
