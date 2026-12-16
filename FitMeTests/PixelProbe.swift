import Testing
import UIKit

/// Whether the pixel at this point of an image is more red than blue. The 1×1 buffer is drawn into while it's alive:
/// a pointer from `&array` passed to `CGContext(data:)` is only valid for that call, not for the later draw.
func isMoreRedThanBlue(_ image: UIImage, at point: CGPoint) throws -> Bool {
    let pixel = try #require(image.cgImage?.cropping(to: CGRect(origin: point, size: CGSize(width: 1, height: 1))))
    var rgba = [UInt8](repeating: 0, count: 4)
    let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return true
    }
    try #require(drawn)
    return rgba[0] > rgba[2]
}

/// One pixel's red, green and blue, from the top left.
func pixel(at point: CGPoint, in image: CGImage) throws -> [UInt8] {
    let one = try #require(image.cropping(to: CGRect(x: point.x, y: point.y, width: 1, height: 1)))
    return try corner(of: one)
}

/// The top-left pixel's red, green and blue.
func corner(of photo: CGImage) throws -> [UInt8] {
    let image = try #require(photo.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)))
    var rgba = [UInt8](repeating: 0, count: 4)
    let drawn = rgba.withUnsafeMutableBytes { buffer -> Bool in
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return true
    }
    try #require(drawn)
    return Array(rgba.prefix(3))
}

/// The red channel of each pixel in the image's top row.
func topRow(of image: CGImage) -> [UInt8] {
    redRow(0, of: image)
}

/// The red channel of each pixel in row `y` of the image, counted from the top.
func redRow(_ y: Int, of image: CGImage) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
    guard let context = CGContext(
        data: &bytes,
        width: image.width,
        height: image.height,
        bitsPerComponent: 8,
        bytesPerRow: image.width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return [] }
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return (0 ..< image.width).map { bytes[(y * image.width + $0) * 4] }
}
