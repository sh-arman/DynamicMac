import Foundation
import ImageIO
import UniformTypeIdentifiers

/// ImageIO helpers that never decode an image at full size just to show it.
nonisolated public enum ImageTools {
    /// Larger images would need gigabytes of memory to convert.
    private static let maxPixelCount = 150_000_000.0

    public static func size(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return size(of: source)
    }

    public static func thumbnail(of data: Data, maxPixels: Int) -> Data? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { image($0, maxPixels: maxPixels) }.flatMap(encode)
    }

    static func thumbnail(of url: URL, maxPixels: Int) -> Data? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { image($0, maxPixels: maxPixels) }.flatMap(encode)
    }

    public static func image(_ data: Data, maxPixels: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { image($0, maxPixels: maxPixels) }
    }

    static func png(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), size(of: source) != nil,
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return encode(image)
    }

    private static func size(of source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Double,
            let height = properties[kCGImagePropertyPixelHeight] as? Double,
            width > 0, height > 0, width * height <= maxPixelCount
        else { return nil }
        return CGSize(width: width, height: height)
    }

    private static func image(_ source: CGImageSource, maxPixels: Int) -> CGImage? {
        guard size(of: source) != nil else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    public static func encode(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
