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

    /// A smaller copy for sending to the AI.
    static func forAI(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return jpeg(image, maxSide: 1024, quality: 0.75)
    }
}
