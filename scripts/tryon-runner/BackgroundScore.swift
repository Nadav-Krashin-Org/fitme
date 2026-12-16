import CoreGraphics
import Foundation

/// How much a try-on changed what's behind the person: the prompt asks for the photo's own background, and this
/// puts a number on it so runs can be compared.
///
/// How it's computed: the picture is resized to the photo's size; each pixel that shows no person in the photo and
/// none in the picture is compared, red, green and blue, and the score is the mean absolute difference as a share of
/// the full range: 0 is the same background, 1 is black against white. The person's outline changes with the clothes,
/// which is why a pixel counts only when it's background in both.
enum BackgroundScore {
    struct Result: Equatable {
        /// 0 to 1.
        let score: Double
        /// How many pixels were compared.
        let pixels: Int
    }

    /// `personInPhoto` and `personInPicture` say for each pixel of the photo's size, row by row from the top, whether
    /// a person is there. Nil when no pixel is background in both, or the images can't be drawn.
    static func compare(
        photo: CGImage,
        picture: CGImage,
        personInPhoto: [Bool],
        personInPicture: [Bool]
    ) -> Result? {
        let (width, height) = (photo.width, photo.height)
        guard personInPhoto.count == width * height, personInPicture.count == width * height,
              let before = pixels(of: photo, width: width, height: height),
              let after = pixels(of: picture, width: width, height: height)
        else { return nil }
        var sum = 0
        var compared = 0
        for index in 0 ..< width * height where !personInPhoto[index] && !personInPicture[index] {
            for channel in 0 ..< 3 {
                sum += abs(Int(before[index * 4 + channel]) - Int(after[index * 4 + channel]))
            }
            compared += 1
        }
        guard compared > 0 else { return nil }
        return Result(score: Double(sum) / Double(compared * 3 * 255), pixels: compared)
    }

    /// The image as RGBA bytes at this size, row by row from the top.
    static func pixels(of image: CGImage, width: Int, height: Int) -> [UInt8]? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? bytes : nil
    }
}
