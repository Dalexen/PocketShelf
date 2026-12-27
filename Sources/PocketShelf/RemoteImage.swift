import SwiftUI

/// Loads artwork from the web, with a small in-memory cache.
@MainActor
final class ImageLoader: ObservableObject {
    private static let cache = NSCache<NSURL, NSImage>()
    @Published private(set) var image: NSImage?
    private var url: URL?

    func load(_ url: URL?) {
        guard url != self.url else { return }
        self.url = url
        image = url.flatMap { Self.cache.object(forKey: $0 as NSURL) }
        guard image == nil, let url else { return }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data else { return }
            Task { @MainActor in
                guard let image = NSImage(data: data) else { return }
                Self.cache.setObject(image, forKey: url as NSURL)
                if self?.url == url { self?.image = image }
            }
        }.resume()
    }
}

struct AppIcon: View {
    let url: URL?
    @StateObject private var loader = ImageLoader()

    var body: some View {
        ZStack {
            Color.primary.opacity(0.08)
            if let image = loader.image { Image(nsImage: image).resizable().scaledToFit() }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
        .onAppear { loader.load(url) }
        .onChange(of: url) { loader.load($0) }
    }
}
