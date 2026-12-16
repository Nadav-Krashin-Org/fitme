import CoreGraphics
import CoreML
import Foundation
import os
import Vision

/// A crop of the photo around the piece is kept to send only when the face detector answered for exactly what would be
/// sent and found no face. Claude draws its box on the photo with the background taken out, so it can't steer the box
/// away from a person behind the piece. A body without a face is still sent: a worn piece showing part of its wearer
/// is a limit Nadav accepted. A cut-out source holds only what was lifted, and isn't checked here.
extension ImagePipeline {
    /// The faces Vision found in `image`: nil when the detector failed or gave no result, which never clears a crop.
    static func facesSeenByVision(in image: CGImage) -> Int? {
        let faces = VNDetectFaceRectanglesRequest()
        do {
            try runOnCPU(faces)
            try VNImageRequestHandler(cgImage: image).perform([faces])
        } catch {
            Logger.imagePipeline.notice("Face detection failed: \(String(describing: error))")
            return nil
        }
        return faces.results?.count
    }

    /// Has `request` run on the CPU: in the Simulator the default device fails every time ("Could not create inference
    /// context", Vision error 9), which would keep every crop there from being sent. The CPU answers there and on a
    /// phone.
    static func runOnCPU(_ request: VNRequest) throws {
        let cpu = try request.supportedComputeStageDevices[.main]?.first { device in
            if case .cpu = device {
                true
            } else {
                false
            }
        }
        if let cpu {
            request.setComputeDevice(cpu, for: .main)
        }
    }

    /// Whether the encoded crop may be sent: read back as it would be uploaded, and found to have no face.
    func showsNoFace(crop: Data) -> Bool {
        let image: CGImage
        do {
            image = try Self.decode(crop)
        } catch {
            Logger.imagePipeline.error("A crop couldn't be read to look for faces: \(String(describing: error))")
            return false
        }
        guard findFaces(image) == 0 else {
            Logger.imagePipeline.notice("A crop isn't sent: a face in it, or the detector didn't answer")
            return false
        }
        return true
    }

    /// For a crop saved before crops were checked for faces, right before it's sent. Off the main actor: Vision is
    /// slow.
    @concurrent
    func isFaceFree(crop: Data) async -> Bool {
        showsNoFace(crop: crop)
    }
}
