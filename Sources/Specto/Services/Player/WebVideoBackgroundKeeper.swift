import Foundation

// MARK: - WebVideoBackgroundKeeper

/// Starts a web video again after WebKit paused it because its app left the screen.
///
/// WebKit pauses a page's video the moment the app goes to the background, and lets it be started
/// again there. So it is started again: after `delay`, because a video started at once plays in
/// name only (its position stood still for as long as the app was away, three times out of three
/// on an iPhone, 2026-12-04), and then looked at again, as a start may not take.
///
/// What the video is doing is asked of its page every time (`YouTubePageVideoState`). The player
/// service's own idea of it can be a second behind just then, and going by that once left a
/// video silent until the app was opened again.
@MainActor
struct WebVideoBackgroundKeeper {
    /// From the app's leaving the screen to the first look at the video.
    var delay: Duration = .milliseconds(450)

    /// Between one look and the next.
    var interval: Duration = .seconds(1)

    /// How many times the video is looked at.
    var looks = 4

    /// - Parameters:
    ///   - isWanted: whether the app is still away with the same video in the web player.
    ///   - videoState: asks the page what its video is doing.
    ///   - resume: starts the video again.
    func keepGoing(
        isWanted: @MainActor () -> Bool,
        videoState: @MainActor () async -> YouTubePageVideoState,
        resume: @MainActor () -> Void
    ) async {
        try? await Task.sleep(for: self.delay)
        for look in 0 ..< self.looks {
            if look > 0 {
                try? await Task.sleep(for: self.interval)
            }
            guard !Task.isCancelled, isWanted() else { return }
            let state = await videoState()
            // The answer took a moment, and the app may be back on screen by now.
            guard !Task.isCancelled, isWanted() else { return }
            switch state {
            case .pausedFromOutside:
                resume()
            case .playing, .stopped:
                return
            }
        }
    }
}
