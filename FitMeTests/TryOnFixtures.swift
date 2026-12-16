import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers
@testable import FitMe

/// Pictures made in code for the try-on tests: no photo of anyone is in the repository.
enum TryOnFixtures {
    /// A picture of this size, a color gradient so it isn't one flat color, as a `CGImage`.
    static func image(width: Int, height: Int, color: UIColor = .systemTeal) -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
            .image { context in
                color.setFill()
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                UIColor.white.setFill()
                context.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
            }
        // Force unwrap: a renderer's image always has a `cgImage`; tests only.
        return drawn.cgImage!
    }

    /// A JPEG as a phone's camera writes it: with where and when it was taken, the camera's make, and an EXIF
    /// orientation (1 is upright; 6 is a photo stored on its side).
    static func cameraJPEG(width: Int, height: Int, orientation: Int = 1) -> Data {
        let data = NSMutableData()
        // Force unwraps: a JPEG destination into memory can't fail; tests only.
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 32.0853,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 34.7818,
                kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:01 10:00:00",
                kCGImagePropertyExifLensModel: "A test lens",
            ],
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "TestCam", kCGImagePropertyTIFFModel: "T1"],
        ]
        CGImageDestinationAddImage(destination, image(width: width, height: height), properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    /// The metadata dictionaries of an encoded image.
    static func properties(of data: Data) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return [:] }
        return properties
    }

    /// A cutout as the closet keeps it: a red piece on a see-through background, wider than tall.
    static func cutout(width: Int = 1200, height: Int = 900) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        }
    }

    /// A folder of its own in the temporary directory.
    static func folder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "TryOn-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}
