import SwiftUI

/// A picture from the network, through the shared `ImageCache`, filling the space it is given.
struct RemoteImage: View {
    let url: URL?

    /// The size it is shown at, in points; the cache keeps a copy scaled down to it.
    var targetSize: CGSize?

    @State private var loaded: (url: URL, image: PlatformImage)?

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                if let image = self.currentImage {
                    Image(platformImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: self.url) {
                guard let url = self.url else { return }
                guard self.currentImage == nil else { return }
                if let image = await ImageCache.shared.image(for: url, targetSize: self.targetSize), !Task.isCancelled {
                    withAnimation(.easeOut(duration: 0.15)) {
                        self.loaded = (url, image)
                    }
                }
            }
            .accessibilityHidden(true)
    }

    /// The image for the current URL: the loaded one, or one already in memory, so a cell that
    /// scrolls back into view doesn't flash its placeholder.
    private var currentImage: PlatformImage? {
        guard let url = self.url else { return nil }
        if let loaded = self.loaded, loaded.url == url {
            return loaded.image
        }
        return ImageCache.shared.cachedImage(for: url, targetSize: self.targetSize)
    }
}
