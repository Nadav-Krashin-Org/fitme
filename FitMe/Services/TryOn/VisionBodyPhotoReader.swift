import CoreGraphics
import Foundation
import Vision

/// Reads a photo with Vision for `BodyPhotoCheck`: how many people and faces, which joints of the body show, and how
/// sharp it is. On the phone only; nothing here leaves it.
enum VisionBodyPhotoReader {
    enum ReadError: Error {
        case unreadable
    }

    /// A joint counts as found from this confidence up. Vision gives joints it can't see, such as ankles below the
    /// photo's edge, a confidence near zero.
    static let leastConfidence: Float = 0.3

    private static let joints: [(VNHumanBodyPoseObservation.JointName, BodyPhotoFindings.Joint)] = [
        (.nose, .nose),
        (.leftShoulder, .leftShoulder),
        (.rightShoulder, .rightShoulder),
        (.leftHip, .leftHip),
        (.rightHip, .rightHip),
        (.leftAnkle, .leftAnkle),
        (.rightAnkle, .rightAnkle),
    ]

    private struct Pose {
        var joints: Set<BodyPhotoFindings.Joint> = []
        var shoulders: BodyPhotoFindings.Shoulders?
    }

    /// Throws when the photo can't be read or Vision doesn't answer: on a phone a photo is never passed unchecked.
    static func read(_ photo: Data) throws -> BodyPhotoFindings {
        guard let image = try? ImagePipeline.orientedImage(from: photo, maxPixels: BodyPhoto.longestSide) else {
            throw ReadError.unreadable
        }
        let counted = try peopleAndFaces(in: image)
        let pose = try measuredPose(in: image)
        return BodyPhotoFindings(
            people: counted.people,
            faces: counted.faces,
            joints: pose?.joints,
            shoulders: pose?.shoulders,
            sharpness: BodyPhotoSharpness.measure(image),
            pixelWidth: image.width,
            pixelHeight: image.height
        )
    }

    /// How many people and how many faces Vision finds.
    static func peopleAndFaces(in image: CGImage) throws -> (people: Int, faces: Int) {
        let people = VNDetectHumanRectanglesRequest()
        // Whole bodies: the default looks for an upper body alone, and would count someone's shoulder at the edge.
        people.upperBodyOnly = false
        let faces = VNDetectFaceRectanglesRequest()
        try ImagePipeline.runOnCPU(people)
        try ImagePipeline.runOnCPU(faces)
        try VNImageRequestHandler(cgImage: image).perform([people, faces])
        return (people.results?.count ?? 0, faces.results?.count ?? 0)
    }

    /// The body's pose, or nil for "not measured". Only the Simulator says that: the pose request can't be set up
    /// there at all (Vision error 9, on the CPU too), and without this no photo could be chosen in it. On a phone and
    /// on a Mac a failure is thrown.
    private static func measuredPose(in image: CGImage) throws -> Pose? {
        #if targetEnvironment(simulator)
        try? pose(in: image)
        #else
        try pose(in: image)
        #endif
    }

    private static func pose(in image: CGImage) throws -> Pose {
        let request = VNDetectHumanBodyPoseRequest()
        try ImagePipeline.runOnCPU(request)
        try VNImageRequestHandler(cgImage: image).perform([request])
        // The first body: with one person there is one, and with more the photo is refused anyway.
        let points = try request.results?.first?.recognizedPoints(.all) ?? [:]
        var pose = Pose()
        for (name, joint) in joints where (points[name]?.confidence ?? 0) >= leastConfidence {
            pose.joints.insert(joint)
        }
        if pose.joints.isSuperset(of: [.leftShoulder, .rightShoulder]),
           let left = points[.leftShoulder]?.location, let right = points[.rightShoulder]?.location {
            pose.shoulders = .init(left: left, right: right)
        }
        return pose
    }
}
