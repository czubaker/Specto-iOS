import Foundation
import Observation

// MARK: - SignedOutWatchReporter

/// Tells YouTube what a signed-in viewer watched where the account's cookies are not.
///
/// A signed-in viewer's shorts play in the store that keeps no cookies (ADR-0074): YouTube's
/// page there counts them for nobody, and they were missing from the account's watch history.
/// So the app says it for the page, through the API, as YouTube's own player would: that the
/// video began, once it has really played for a moment, and how far it got, once it is left.
///
/// Only the web player in the cookie-free store is watched, and only while an account is signed
/// in. That is a short today. The app's own player plays without the account too and is left
/// alone: what it plays was not asked to be reported.
@MainActor
final class SignedOutWatchReporter {
    /// One video being watched this way.
    private struct Watch {
        let videoId: String
        let accountGeneration: UInt64
        /// The furthest it has played, in seconds. A short that went round has played whole.
        var furthest: Double = 0
        var length: Double = 0
        /// The report that it began, sent once it has played `secondsBeforeItCounts`.
        var beginning: Task<YouTubeWatchReport?, Never>?
    }

    /// A video counts as watched once it has played this far: one that only flashed by while
    /// the feed was swiped is not in the history.
    private static let secondsBeforeItCounts = 1.0

    private let player: YouTubePlayerService
    private let auth: AuthService
    private let client: any YouTubeClientProtocol
    private let controller = MobilePlaybackController.shared
    private let logger = DiagnosticsLogger.player
    private var watch: Watch?

    init(player: YouTubePlayerService, auth: AuthService, client: any YouTubeClientProtocol) {
        self.player = player
        self.auth = auth
        self.client = client
        self.observe()
    }

    /// Looks again whenever anything it looked at changes.
    private func observe() {
        withObservationTracking {
            self.note()
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.observe()
            }
        }
    }

    private var playsWithoutTheAccount: Bool {
        self.auth.hasPersonalAccount && self.controller.engine == .web && self.controller.usesCookieFreeDataStore
    }

    private func note() {
        let videoId = self.playsWithoutTheAccount ? self.player.currentVideo?.videoId : nil
        let accountGeneration = self.auth.accountIdentityGeneration
        if self.watch?.videoId != videoId || self.watch?.accountGeneration != accountGeneration {
            self.finish()
            self.watch = videoId.map { Watch(videoId: $0, accountGeneration: accountGeneration) }
        }
        // The position is read only while there is something to report: it changes several
        // times a second, and each change brings this here again.
        guard var watch = self.watch else { return }
        let progress = self.player.progress
        guard self.player.isPlaying, !self.player.isShowingAd, !self.player.isPlaybackLoading, progress > 0 else { return }
        watch.length = self.player.duration
        watch.furthest = max(watch.furthest, progress)
        if watch.beginning == nil, progress >= Self.secondsBeforeItCounts {
            watch.beginning = Task { [client, logger, videoId = watch.videoId] in
                do {
                    let report = try await client.beginWatchReport(videoId: videoId)
                    logger.info("Watch report: \(report == nil ? "nothing to report" : "playback reported", privacy: .public)")
                    return report
                } catch {
                    logger.info("Watch report: playback not reported (\(String(describing: type(of: error)), privacy: .public))")
                    return nil
                }
            }
        }
        self.watch = watch
    }

    /// The video is left, or the account is: what was begun is told how far it got.
    private func finish() {
        guard let watch = self.watch, let beginning = watch.beginning else { return }
        let seconds = watch.length > 0 ? min(watch.furthest, watch.length) : watch.furthest
        Task { [client, logger] in
            guard let report = await beginning.value else { return }
            do {
                try await client.finishWatchReport(report, seconds: seconds)
                logger.info("Watch report: \(Int(seconds)) s watched reported")
            } catch {
                logger.info("Watch report: watch time not reported (\(String(describing: type(of: error)), privacy: .public))")
            }
        }
    }
}
