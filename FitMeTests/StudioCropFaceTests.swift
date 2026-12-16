import CoreGraphics
import Foundation
import os
import Testing
import UIKit
@testable import FitMe

/// A crop of the photo is kept to send only when the face detector answered for exactly what would be sent and found no
/// face: Claude draws its box on the photo with the background taken out, so it can't steer around a person behind the
/// piece. Both ways a crop is made are checked: a cutout that missed much of the piece, and nothing lifted at all.
struct StudioCropFaceTests {
    private static let side = 400
    /// The piece, and the tagger's box around it (the tagging square is the photo here).
    private static let piece = CGRect(x: 100, y: 100, width: 200, height: 200)
    private let box = ItemBox(x0: 250, y0: 250, x1: 750, y1: 750)

    enum Lifted: Sendable {
        /// Vision found only a corner of the piece: too little of the box for a cutout, so the photo is cropped.
        case aCorner
        /// Nothing was lifted: the photo is cropped to the box.
        case nothing
    }

    /// An indigo piece on white, with what was lifted from it.
    private func photo(lifted: Lifted) -> ProcessedPhoto {
        let side = Self.side
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let jpeg = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .jpegData(withCompressionQuality: 0.95) { context in
                UIColor.white.setFill()
                context.fill(CGRect(x: 0, y: 0, width: side, height: side))
                UIColor.systemIndigo.setFill()
                context.fill(Self.piece)
            }
        let corner = CGRect(x: 100, y: 100, width: 80, height: 80)
        let instances = switch lifted {
        case .aCorner:
            SubjectInstances(
                width: side,
                height: side,
                masks: [(0 ..< side * side).map { corner.contains(CGPoint(x: $0 % side, y: $0 / side)) ? 255 : 0 }],
                isFromVision: true
            )
        case .nothing:
            SubjectInstances.none(width: side, height: side)
        }
        return ProcessedPhoto(
            photoJPEG: jpeg,
            cutoutPNG: Data(),
            taggingJPEG: Data(),
            colors: [],
            hasCutout: !instances.isEmpty,
            reading: PhotoReading(
                correction: .none,
                instances: instances,
                likelyPiece: instances.isEmpty ? [] : [0],
                taggingFrame: CGRect(x: 0, y: 0, width: side, height: side)
            )
        )
    }

    /// A pipeline whose face detector answers `faces`, recording the size of each image it was asked about. Its people
    /// detector says a person is there, which must not matter for a crop: only a face vetoes one.
    private func pipeline(faces: Int?, asked: OSAllocatedUnfairLock<[CGSize]>) -> ImagePipeline {
        ImagePipeline(
            findPeople: { _ in .human },
            findFaces: { image in
                asked.withLock { $0.append(CGSize(width: image.width, height: image.height)) }
                return faces
            }
        )
    }

    @Test(arguments: [Lifted.aCorner, .nothing])
    func aCropWithNoFaceIsKeptToSend(lifted: Lifted) async throws {
        let asked = OSAllocatedUnfairLock(initialState: [CGSize]())

        let cropped = try await pipeline(faces: 0, asked: asked).crop(photo(lifted: lifted), to: box, turn: .upright)

        let source = try ImagePipeline.decode(#require(cropped.studioSource))
        #expect(cropped.studioSourceIsCrop)
        #expect(source.width == 200 && source.height == 200, "the box without its margin")
        #expect(
            asked.withLock { $0 } == [CGSize(width: source.width, height: source.height)],
            "asked once, about what's sent"
        )
    }

    /// A face, or a detector that failed or gave no result: nothing is sent, and the phone's version is kept.
    @Test(arguments: [Lifted.aCorner, .nothing], [1, nil])
    func aCropThatMayShowAFaceIsNotKept(lifted: Lifted, faces: Int?) async throws {
        let asked = OSAllocatedUnfairLock(initialState: [CGSize]())

        let cropped = try await pipeline(faces: faces, asked: asked).crop(
            photo(lifted: lifted),
            to: box,
            turn: .upright
        )

        #expect(cropped.studioSource == nil)
        #expect(!cropped.isTooClose, "not a close-up: there's simply nothing to send")
        #expect(asked.withLock { $0 }.count == 1)
        let phone = try ImagePipeline.decode(cropped.cutoutPNG)
        #expect(phone.width == ImagePipeline.cutoutSide, "the phone's version is still made")
    }

    /// The detector looks at the crop as it's sent: after the upload's half turn.
    @Test func theCropIsLookedAtAsItIsTurnedForTheUpload() async throws {
        let seen = OSAllocatedUnfairLock(initialState: [UInt8]())
        let pipeline = ImagePipeline(findFaces: { image in
            seen.withLock { $0 = topRow(of: image) }
            return 0
        })
        // The top of the box is white, its bottom indigo: turned upside down, the top row is indigo.
        let tall = ItemBox(x0: 250, y0: 200, x1: 750, y1: 500)

        let cropped = try await pipeline.crop(photo(lifted: .nothing), to: tall, turn: .halfTurn)

        let sent = try topRow(of: ImagePipeline.decode(#require(cropped.studioSource)))
        let looked = seen.withLock { $0 }
        #expect(looked.count == sent.count)
        #expect(zip(looked, sent).allSatisfy { abs(Int($0) - Int($1)) <= 8 }, "the detector saw what's sent")
        #expect(looked.first.map { $0 < 200 } == true, "the indigo bottom of the box, turned to the top")
    }

    /// A cutout source holds only what was lifted: not looked at for faces.
    @Test func aCutOutSourceIsNotLookedAtForFaces() async throws {
        let asked = OSAllocatedUnfairLock(initialState: [CGSize]())
        var whole = photo(lifted: .nothing)
        let side = Self.side
        whole.reading = try PhotoReading(
            correction: .none,
            instances: SubjectInstances(
                width: side,
                height: side,
                masks: [(0 ..< side * side).map { Self.piece.contains(CGPoint(x: $0 % side, y: $0 / side)) ? 255 : 0 }],
                isFromVision: true
            ),
            likelyPiece: [0],
            taggingFrame: #require(whole.reading).taggingFrame
        )

        let cropped = try await pipeline(faces: 1, asked: asked).crop(whole, to: box, turn: .upright)

        #expect(cropped.studioSource != nil)
        #expect(!cropped.studioSourceIsCrop)
        #expect(asked.withLock { $0 }.isEmpty)
    }

    /// Vision's own face detector on a plain photo with no face in it: it answers, and finds none. The Simulator and
    /// the device both run it; a detector that failed here would veto every crop.
    @Test func visionFindsNoFaceInAPlainPhoto() throws {
        let image = try ImagePipeline.decode(photo(lifted: .nothing).photoJPEG)

        #expect(ImagePipeline.facesSeenByVision(in: image) == 0)
    }
}
