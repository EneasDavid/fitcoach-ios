import Foundation
#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#elseif canImport(AppKit)
import AppKit
typealias PlatformImage = NSImage
#endif

/// Pictures already decoded. SwiftUI re-evaluates a card's `body` many times while scrolling; decoding its JPEG each time is what makes a
/// feed stutter. `NSCache` is thread-safe and empties itself under memory pressure.
final class DecodedImages: @unchecked Sendable {
    static let shared = DecodedImages()
    private let cache = NSCache<NSData, PlatformImage>()

    private init() { cache.totalCostLimit = 40 * 1_024 * 1_024 }

    func image(for data: Data) -> PlatformImage? {
        let key = data as NSData
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = PlatformImage(data: data) else { return nil }
        // Decoded size, not file size: four bytes a pixel.
        cache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height * 4))
        return image
    }
}
