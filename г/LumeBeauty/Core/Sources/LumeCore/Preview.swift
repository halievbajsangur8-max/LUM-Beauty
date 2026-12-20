import CoreGraphics
import Foundation
import ImageIO

public enum Preview {
    public static let maxEdge = 1600

    /// Decode directly at display size. Apply EXIF orientation exactly once.
    public static func decode(_ data: Data, limit: Int = maxEdge) throws -> CGImage {
        guard limit > 0,
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            CGImageSourceGetCount(source) > 0
        else { throw Failure.unreadable }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(limit, maxEdge),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw Failure.unreadable }
        return image
    }

    public enum Failure: Error { case unreadable }
}
