import SwiftUI

// MARK: - PlaybackOptionsMenu

/// Speed, quality, captions and audio track, as the player reports them for the current video,
/// and the sleep timer.
struct PlaybackOptionsMenu: View {
    @Environment(YouTubePlayerService.self) private var player

    @State private var sleepTimer = SleepTimer.shared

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
        Menu {
            SleepTimerMenuContent()
        } label: {
            Label(String(localized: "Sleep Timer"), systemImage: self.sleepTimer.isActive ? "moon.zzz.fill" : "moon.zzz")
        }
    }
}

// MARK: - SleepTimerButton

/// The sleep timer on the music player's page: a moon, filled and tinted while the timer runs,
/// with its choices in a menu.
struct SleepTimerButton: View {
    @State private var timer = SleepTimer.shared

    var body: some View {
        Menu {
            SleepTimerMenuContent()
        } label: {
            Image(systemName: self.timer.isActive ? "moon.zzz.fill" : "moon.zzz")
                .font(.title3.weight(.medium))
                .foregroundStyle(self.timer.isActive ? AnyShapeStyle(PackageResourceLookup.brandAccent) : AnyShapeStyle(.primary))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityLabel(String(localized: "Sleep Timer"))
        .accessibilityAddTraits(self.timer.isActive ? .isSelected : [])
    }
}
