import SwiftUI

// MARK: - YouTubeSettingsScreen

/// The settings of the app's YouTube part: how videos play, which parts of them are skipped,
/// and what its tab bar holds.
struct YouTubeSettingsScreen: View {
    @State private var settings = SettingsManager.shared

    var body: some View {
        @Bindable var settings = self.settings

        Form {
            Section {
                Toggle(String(localized: "Autoplay"), isOn: $settings.youtubeAutoplayEnabled)
                Toggle(String(localized: "Specto's Own Player"), isOn: $settings.usesOwnPlayer)
                Toggle(String(localized: "Automatic Picture in Picture"), isOn: $settings.automaticPictureInPicture)
                    .disabled(!settings.usesOwnPlayer)
            } header: {
                Text(String(localized: "Playback"))
            } footer: {
                Text(String(
                    localized: "YouTube offers some videos as a plain stream. Specto plays those in the system's own player: no ads, and Picture in Picture starts by itself when you leave the app. All other videos play in YouTube's player."
                ))
            }
            .onChange(of: settings.automaticPictureInPicture) { _, isOn in
                NativeVideoPlayer.shared.startsPictureInPictureAutomatically = isOn
            }

            SponsorBlockSection()

            DockSection()
        }
        .navigationTitle(String(localized: "YouTube"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - MusicSettingsScreen

/// The settings of the app's YouTube Music part: where a song comes up, and what of it is
/// skipped.
///
/// Songs play in YouTube's player, so the own player and Picture in Picture are not here, and
/// YouTube Music's tabs are always the same three.
struct MusicSettingsScreen: View {
    @State private var settings = SettingsManager.shared

    var body: some View {
        @Bindable var settings = self.settings

        Form {
            Section {
                Toggle(String(localized: "Open the Player When a Song Starts"), isOn: $settings.musicOpensPlayer)
            } header: {
                Text(String(localized: "Playback"))
            } footer: {
                Text(String(localized: "Otherwise a song starts in the mini player, and you can go on browsing."))
            }

            Section {
                Toggle(String(localized: "Skip Non-Music Parts"), isOn: $settings.musicSkipsNonMusicParts)
            } footer: {
                Text(String(
                    localized: "In a music video, the parts without music are skipped: talk before the song, a scene in the middle, the credits. The parts are marked by SponsorBlock's community."
                ))
            }
            .onChange(of: settings.musicSkipsNonMusicParts) { _, _ in
                SponsorBlockController.shared.reload()
            }
        }
        .navigationTitle(String(localized: "YouTube Music"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
