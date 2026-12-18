import SwiftUI
import UniformTypeIdentifiers
import ImageIO
import AVFoundation

struct MediaFile: Hashable, Sendable {
    static let previewSize = CGSize(width: 204, height: 144)
    static let pixelLimit = Int(previewSize.width * 2)

    let url: URL
    let modified: Date?
    let size: Int?
    let video: Bool

    init?(_ entry: Entry) {
        guard !entry.folder, let type = UTType(filenameExtension: entry.url.pathExtension),
              type.conforms(to: .image) || type.conforms(to: .movie) else { return nil }
        url = entry.url
        modified = entry.modified
        size = entry.size
        video = type.conforms(to: .movie)
    }

    // Decode only a small preview, respecting camera orientation.
    func preview() async -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let limit = Self.pixelLimit
        if video {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: limit, height: limit)
            let seconds = (try? await asset.load(.duration).seconds) ?? 0
            let time = seconds.isFinite && seconds > 0 ? min(1, seconds / 4) : 0
            guard !Task.isCancelled else { return nil }
            let frame = try? await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
            if let frame { return frame.image }
            guard !Task.isCancelled, time > 0 else { return nil }
            return try? await generator.image(at: .zero).image
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

@MainActor private final class ThumbnailLoader: ObservableObject {
    private static let cache: NSCache<NSObject, CGImage> = {
        let cache = NSCache<NSObject, CGImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 400
        return cache
    }()
    @Published var image: CGImage?

    func load(_ media: MediaFile) async {
        let key = AnyHashable(media) as NSObject
        image = Self.cache.object(forKey: key)
        guard image == nil, let result = await media.preview(), !Task.isCancelled else { return }
        Self.cache.setObject(result, forKey: key, cost: result.bytesPerRow * result.height)
        image = result
    }
}

struct MediaThumbnail: View {
    let media: MediaFile
    @StateObject private var loader = ThumbnailLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                Image(decorative: image, scale: 2)
                    .resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .overlay(alignment: .bottomTrailing) {
                        if media.video {
                            Image(systemName: "play.fill").font(.system(size: 11))
                                .foregroundStyle(.white).padding(6)
                                .background(.black.opacity(0.65), in: Circle()).padding(5)
                        }
                    }
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: media.url.path))
                    .resizable().frame(width: 24, height: 24)
            }
        }
        .frame(width: MediaFile.previewSize.width, height: MediaFile.previewSize.height)
        .accessibilityHidden(true)
        .task(id: media) { await loader.load(media) }
    }
}
