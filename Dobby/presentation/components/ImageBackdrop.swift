//
//  ImageBackdrop.swift
//  Dobby
//

import UIKit

/// Builds the blurred fill shown behind product photos that do not match the card shape.
/// Keep thresholds in sync with Android `ImageBackdrop.kt`.
enum ImageBackdrop {
    private static let maxSide = 64
    private static let lightChannel: UInt8 = 235
    private static let lightEdgeFraction = 0.85
    private static let blurRadius = 4
    private static let blurPasses = 3

    /// Returns nil when the photo has a white or transparent background and looks fine on white.
    static func make(from image: UIImage, containerAspect: CGFloat) -> UIImage? {
        guard let source = image.cgImage, source.width > 0, source.height > 0 else { return nil }
        let ratio = CGFloat(maxSide) / CGFloat(max(source.width, source.height))
        let width = max(4, Int(CGFloat(source.width) * ratio))
        let height = max(4, Int(CGFloat(source.height) * ratio))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ), let data = context.data else { return nil }

        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(UIColor.white.cgColor)
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(source, in: rect)

        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let barsOnSides = CGFloat(source.width) / CGFloat(source.height) < containerAspect
        if hasLightEdges(pixels, width: width, height: height, barsOnSides: barsOnSides) {
            return nil
        }
        blur(pixels, width: width, height: height)
        return context.makeImage().map { UIImage(cgImage: $0) }
    }

    /// Only checks the two edges that touch the empty bars.
    private static func hasLightEdges(
        _ pixels: UnsafeMutablePointer<UInt8>,
        width: Int,
        height: Int,
        barsOnSides: Bool
    ) -> Bool {
        let length = barsOnSides ? height : width
        var light = 0
        for i in 0..<length {
            let first = barsOnSides ? i * width : i
            let last = barsOnSides ? i * width + width - 1 : (height - 1) * width + i
            for index in [first, last] {
                let p = index * 4
                if min(pixels[p], pixels[p + 1], pixels[p + 2]) >= lightChannel { light += 1 }
            }
        }
        return Double(light) >= Double(length * 2) * lightEdgeFraction
    }

    private static func blur(_ pixels: UnsafeMutablePointer<UInt8>, width: Int, height: Int) {
        for _ in 0..<blurPasses {
            let copy = Array(UnsafeBufferPointer(start: pixels, count: width * height * 4))
            for y in 0..<height {
                for x in 0..<width {
                    var sum = (0, 0, 0)
                    var count = 0
                    for ny in max(0, y - blurRadius)...min(height - 1, y + blurRadius) {
                        for nx in max(0, x - blurRadius)...min(width - 1, x + blurRadius) {
                            let p = (ny * width + nx) * 4
                            sum.0 += Int(copy[p])
                            sum.1 += Int(copy[p + 1])
                            sum.2 += Int(copy[p + 2])
                            count += 1
                        }
                    }
                    let p = (y * width + x) * 4
                    pixels[p] = UInt8(sum.0 / count)
                    pixels[p + 1] = UInt8(sum.1 / count)
                    pixels[p + 2] = UInt8(sum.2 / count)
                }
            }
        }
    }
}

/// Remembers each result, including "no backdrop needed", so scrolling does not recompute it.
final class ImageBackdropStore: @unchecked Sendable {
    static let shared = ImageBackdropStore()

    private final class Entry {
        let image: UIImage?
        init(_ image: UIImage?) { self.image = image }
    }

    private let cache = NSCache<NSString, Entry>()

    private init() {
        cache.countLimit = 300
    }

    func backdrop(for image: UIImage, key: String, containerAspect: CGFloat) async -> UIImage? {
        let cacheKey = "\(key)#\(containerAspect)" as NSString
        if let hit = cache.object(forKey: cacheKey) { return hit.image }
        let result = await Task.detached(priority: .userInitiated) {
            ImageBackdrop.make(from: image, containerAspect: containerAspect)
        }.value
        cache.setObject(Entry(result), forKey: cacheKey)
        return result
    }
}
