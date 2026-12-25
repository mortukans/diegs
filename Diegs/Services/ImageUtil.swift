import ImageIO
import UIKit

enum ImageUtil {
    /// Shrinks an image so its longer side is at most `maxSide` and encodes it as JPEG.
    static func jpeg(_ image: UIImage, maxSide: CGFloat = 1600, quality: CGFloat = 0.8) -> Data? {
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    private static let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 80_000_000
        return cache
    }()

    /// A small decoded copy for lists: full photos of a whole wardrobe would not fit in memory.
    static func thumbnail(_ data: Data, maxSide: Int) -> UIImage? {
        var hasher = Hasher()
        hasher.combine(data.count)
        hasher.combine(data.dropFirst(data.count / 2).prefix(64).map { $0 })
        hasher.combine(data.suffix(64).map { $0 })
        let key = "\(hasher.finalize())-\(maxSide)" as NSString
        if let hit = thumbnails.object(forKey: key) { return hit }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = UIImage(cgImage: small)
        thumbnails.setObject(image, forKey: key, cost: small.bytesPerRow * small.height)
        return image
    }

    /// A smaller copy for sending to the AI.
    static func forAI(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return jpeg(image, maxSide: 1024, quality: 0.75)
    }
}
