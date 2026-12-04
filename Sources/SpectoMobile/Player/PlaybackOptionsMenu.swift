import SwiftUI

// MARK: - PlaybackOptionsMenu

/// Speed, quality, captions and audio track, as the player reports them for the current video.
struct PlaybackOptionsMenu: View {
    @Environment(YouTubePlayerService.self) private var player

    var body: some View {
        if !self.player.playbackRateOptions.isEmpty {
            Picker(selection: Binding(
                get: { self.player.playbackRate },
                set: { self.player.selectPlaybackRate($0) }
            )) {
                ForEach(self.player.playbackRateOptions, id: \.self) { rate in
                    Text(YouTubePlaybackRate.displayName(for: rate)).tag(rate)
                }
            } label: {
                Label(String(localized: "Playback speed"), systemImage: "gauge.with.dots.needle.67percent")
            }
            .pickerStyle(.menu)
        }
        if !self.player.qualityLevels.isEmpty {
            Picker(selection: Binding(
                get: { self.player.currentQuality ?? "" },
                set: { self.player.selectQuality($0) }
            )) {
                ForEach(self.player.qualityLevels, id: \.self) { level in
                    Text(YouTubeQuality.displayName(for: level)).tag(level)
                }
            } label: {
                Label(String(localized: "Video quality"), systemImage: "sparkles.tv")
            }
            .pickerStyle(.menu)
        }
        if !self.player.captionTracks.isEmpty {
            Picker(selection: Binding(
                get: { self.player.activeCaptionLanguageCode ?? "" },
                set: { self.player.selectCaptionTrack(languageCode: $0.isEmpty ? nil : $0) }
            )) {
                Text(String(localized: "Off")).tag("")
                ForEach(self.player.captionTracks) { track in
                    Text(track.displayName).tag(track.languageCode)
                }
            } label: {
                Label(String(localized: "Closed captions"), systemImage: "captions.bubble")
            }
            .pickerStyle(.menu)
        }
        if self.player.audioTracks.count > 1 {
            Picker(selection: Binding(
                get: { self.player.activeAudioTrackID ?? "" },
                set: { self.player.selectAudioTrack(id: $0) }
            )) {
                ForEach(self.player.audioTracks) { track in
                    Text(track.displayName).tag(track.id)
                }
            } label: {
                Label(String(localized: "Audio track"), systemImage: "waveform")
            }
            .pickerStyle(.menu)
        }
    }
}
