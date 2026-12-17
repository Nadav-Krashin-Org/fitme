import CoreGraphics
import Foundation

/// What Vision found in a photo of the user, as far as the checks need it.
struct BodyPhotoFindings: Equatable, Sendable {
    enum Joint: CaseIterable, Sendable {
        case nose, leftShoulder, rightShoulder, leftHip, rightHip, leftAnkle, rightAnkle
    }

    var people: Int
    var faces: Int
    /// The joints the body pose found with enough confidence. Nil when the pose couldn't be measured at all, which
    /// only the Simulator's reader says (`VisionBodyPhotoReader`): the rules that need the pose are then skipped.
    var joints: Set<Joint>?
    /// Where the shoulders are, in the photo's own proportions (0 to 1 across and up), when both were found.
    var shoulders: Shoulders?
    /// `BodyPhotoSharpness.measure`: higher is sharper.
    var sharpness: Double
    var pixelWidth: Int
    var pixelHeight: Int

    struct Shoulders: Equatable, Sendable {
        var left: CGPoint
        var right: CGPoint
    }
}

/// Why a photo can't be used: it has to be taken again.
enum BodyPhotoProblem: Equatable, Sendable {
    case landscape
    case tooSmall
    case noOne
    case severalPeople
    case noFace
    case bodyCutOff

    var message: String {
        switch self {
        case .landscape: "Hold the phone upright: the photo has to be taller than it's wide."
        case .tooSmall: "This photo is too small. Use a larger one."
        case .noOne: "No one found in this photo. Stand where all of you shows."
        case .severalPeople: "More than one person here. Use a photo of you alone."
        case .noFace: "Your face doesn't show. Face the camera."
        case .bodyCutOff: "Step back so more of you shows."
        }
    }
}

/// What may make a try-on come out worse, without stopping it.
enum BodyPhotoWarning: String, Equatable, Sendable {
    case feetCutOff
    case blurry
    case notFacing

    var message: String {
        switch self {
        case .feetCutOff: "Your feet are cut off: the shoes will be guessed."
        case .blurry: "This photo is blurry: the picture may come out soft."
        case .notFacing: "You're turned to the side: face the camera, shoulders level."
        }
    }

    /// What to do about it, said under the kept photo. None where the warning already says.
    var fix: String? {
        switch self {
        case .feetCutOff: "Step back until your feet show, and replace the photo."
        case .blurry: "Hold the phone still in good light, and replace the photo."
        case .notFacing: nil
        }
    }
}

enum BodyPhotoVerdict: Equatable, Sendable {
    case retake(BodyPhotoProblem)
    case ok(warnings: [BodyPhotoWarning])
}

/// Whether a photo of the user will do for try-ons, from what Vision found in it. Pure, so every rule is tested
/// without a photo of anyone.
enum BodyPhotoCheck {
    /// Under this the photo counts as blurry. Measured on the photo shrunk to 512 pixels (`BodyPhotoSharpness`),
    /// where a sharp photo of a person against a wall measures in the hundreds and a shaken or out-of-focus one in
    /// the tens. A first value, to be set from the staging runs, which print each photo's measure; it only warns.
    static let blurryBelow = 60.0
    /// The shoulders count as level while one is higher than the other by at most this share of the distance between
    /// them: about 11 degrees. Someone turned to the side has shoulders close together across the photo, so the same
    /// rule catches them.
    static let levelShoulders = 0.2

    static func verdict(_ found: BodyPhotoFindings) -> BodyPhotoVerdict {
        // The size first: it's what the proxy refuses, whatever else the photo shows.
        guard found.pixelHeight > found.pixelWidth else { return .retake(.landscape) }
        guard found.pixelHeight >= BodyPhoto.leastHeight else { return .retake(.tooSmall) }
        guard found.people > 0 else { return .retake(.noOne) }
        guard found.people == 1, found.faces <= 1 else { return .retake(.severalPeople) }
        guard found.faces == 1 else { return .retake(.noFace) }
        let body: Set<BodyPhotoFindings.Joint> = [.nose, .leftShoulder, .rightShoulder, .leftHip, .rightHip]
        if let joints = found.joints, !body.isSubset(of: joints) {
            return .retake(.bodyCutOff)
        }

        var warnings: [BodyPhotoWarning] = []
        if let joints = found.joints, !joints.isSuperset(of: [.leftAnkle, .rightAnkle]) {
            warnings.append(.feetCutOff)
        }
        if found.sharpness < blurryBelow {
            warnings.append(.blurry)
        }
        if found.joints != nil, !isFacing(found.shoulders) {
            warnings.append(.notFacing)
        }
        return .ok(warnings: warnings)
    }

    private static func isFacing(_ shoulders: BodyPhotoFindings.Shoulders?) -> Bool {
        guard let shoulders else { return false }
        let across = abs(shoulders.left.x - shoulders.right.x)
        let rise = abs(shoulders.left.y - shoulders.right.y)
        return across > 0 && rise <= across * levelShoulders
    }
}

/// How sharp a photo is: the variance of its Laplacian (each pixel against its four neighbors), on the photo in gray
/// and shrunk so its long side is 512 pixels. Edges give large values on both sides of zero, so a sharp photo's
/// variance is high and a blurred one's low, whatever the photo's size was.
enum BodyPhotoSharpness {
    static let side = 512

    static func measure(_ image: CGImage) -> Double {
        let scale = Double(side) / Double(max(image.width, image.height, 1))
        let width = max(3, Int((Double(image.width) * scale).rounded()))
        let height = max(3, Int((Double(image.height) * scale).rounded()))
        var gray = [UInt8](repeating: 0, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        var sum = 0.0
        var sumOfSquares = 0.0
        for y in 1 ..< height - 1 {
            for x in 1 ..< width - 1 {
                let at = y * width + x
                let neighbors = Int(gray[at - 1]) + Int(gray[at + 1]) + Int(gray[at - width]) + Int(gray[at + width])
                let laplacian = Double(neighbors - 4 * Int(gray[at]))
                sum += laplacian
                sumOfSquares += laplacian * laplacian
            }
        }
        let count = Double((width - 2) * (height - 2))
        let mean = sum / count
        return sumOfSquares / count - mean * mean
    }
}
