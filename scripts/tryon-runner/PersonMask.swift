import CoreGraphics
import CoreVideo
import Foundation
import Vision

/// Where a person is in an image, by Vision's person segmentation: for `BackgroundScore`.
enum PersonMask {
    /// For each pixel of a `width` by `height` grid laid over the image, row by row from the top, whether a person is
    /// there. Nil when Vision gives no mask.
    static func mask(of image: CGImage, width: Int, height: Int) throws -> [Bool]? {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try ImagePipeline.runOnCPU(request)
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let maskWidth = CVPixelBufferGetWidth(buffer)
        let maskHeight = CVPixelBufferGetHeight(buffer)
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        // Row by row: the buffer's rows can be longer than its width.
        var tight = Data(capacity: maskWidth * maskHeight)
        for row in 0 ..< maskHeight {
            tight.append(Data(bytes: base + row * stride, count: maskWidth))
        }
        guard let provider = CGDataProvider(data: tight as CFData), let small = CGImage(
            width: maskWidth,
            height: maskHeight,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: maskWidth,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        ) else { return nil }

        var gray = [UInt8](repeating: 0, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(small, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        // Half-way: the mask's edge is soft, and a pixel half a person's counts as theirs.
        return gray.map { $0 >= 128 }
    }
}
