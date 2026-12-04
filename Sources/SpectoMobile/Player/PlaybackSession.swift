import AVFAudio
import SwiftUI

/// What iOS needs around the players for sound to behave like a media app's.
@MainActor
final class PlaybackSession {
    private let player: YouTubePlayerService
    private static let logger = DiagnosticsLogger.player

    init(player: YouTubePlayerService) {
        self.player = player
        // Play with the silent switch on, and keep playing with the screen locked.
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        } catch {
            Self.logger.error("Could not set the audio session category: \(error.localizedDescription)")
        }
    }

    /// Takes the sound for Specto. Called when a player starts; Picture in Picture and the lock
    /// screen controls need an active session.
    ///
    /// Not on the main thread: taking the sound waits for the system's audio service, and the
    /// screen would stand still for as long. A player that starts meanwhile takes the sound
    /// itself.
    static func activateAudio() {
        Task.detached(priority: .userInitiated) {
            do {
                try AVAudioSession.sharedInstance().setActive(true)
            } catch {
                DiagnosticsLogger.player.error("Could not activate the audio session: \(error.localizedDescription)")
            }
        }
    }

    /// WebKit pauses a page's video when its app leaves the screen. A video that was playing in
    /// YouTube's web player is started again a moment later, so the sound carries on in the
    /// background. Specto's own player carries on by itself.
    func scenePhaseChanged(to phase: ScenePhase) {
        if self.player.currentVideo != nil {
            let position = Int(self.player.progress)
            Self.logger.info("Scene is \(String(describing: phase)); playing: \(self.player.isPlaying), at \(position) s")
        }
        guard phase == .background,
              MobilePlaybackController.shared.engine == .web,
              self.player.isPlaying,
              let videoId = self.player.currentVideo?.videoId
        else { return }
        Task { [player] in
            try? await Task.sleep(for: .milliseconds(450))
            guard player.currentVideo?.videoId == videoId, !player.isPlaying else { return }
            player.resume()
        }
    }
}
