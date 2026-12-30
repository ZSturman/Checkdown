import CoreGraphics
import Foundation

/// A picture as plain red, green, blue bytes in a known color space.
struct PixelImage {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init?(_ image: CGImage, crop: CGRect? = nil, maximumWidth: Int? = nil) {
        guard let source = crop.map({ image.cropping(to: $0.integral) }) ?? image, source.width > 0, source.height > 0 else { return nil }
        let scale = min(1, Double(maximumWidth ?? source.width) / Double(source.width))
        let width = max(1, Int(Double(source.width) * scale))
        let height = max(1, Int(Double(source.height) * scale))
        var storage = [UInt8](repeating: 255, count: width * height * 4)
        let isDrawn = storage.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }
        self.width = width
        self.height = height
        bytes = storage
    }

    /// A smaller copy, or the picture itself when it is already that size.
    static func scaled(_ image: CGImage, width: Int) -> CGImage? {
        guard width < image.width else { return image }
        let height = image.height * width / image.width
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    @inline(__always) func rgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        let index = (y * width + x) * 4
        return (Int(bytes[index]), Int(bytes[index + 1]), Int(bytes[index + 2]))
    }
}

struct PixelBox: Hashable {
    var minX: Int, minY: Int, maxX: Int, maxY: Int
    var count: Int
    var width: Int { maxX - minX + 1 }
    var height: Int { maxY - minY + 1 }
}

/// Finds groups of touching pixels that pass a test.
func connectedBoxes(width: Int, height: Int, where matches: (Int, Int) -> Bool) -> [PixelBox] {
    var isOpen = [Bool](repeating: false, count: width * height)
    for y in 0..<height { for x in 0..<width { isOpen[y * width + x] = matches(x, y) } }
    var boxes: [PixelBox] = []
    var stack: [Int] = []
    for start in isOpen.indices where isOpen[start] {
        isOpen[start] = false
        stack.append(start)
        var box = PixelBox(minX: start % width, minY: start / width, maxX: start % width, maxY: start / width, count: 0)
        while let index = stack.popLast() {
            let x = index % width, y = index / width
            box.count += 1
            box.minX = min(box.minX, x); box.maxX = max(box.maxX, x)
            box.minY = min(box.minY, y); box.maxY = max(box.maxY, y)
            if x > 0, isOpen[index - 1] { isOpen[index - 1] = false; stack.append(index - 1) }
            if x < width - 1, isOpen[index + 1] { isOpen[index + 1] = false; stack.append(index + 1) }
            if y > 0, isOpen[index - width] { isOpen[index - width] = false; stack.append(index - width) }
            if y < height - 1, isOpen[index + width] { isOpen[index + width] = false; stack.append(index + width) }
        }
        boxes.append(box)
    }
    return boxes
}
