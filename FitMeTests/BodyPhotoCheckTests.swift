import CoreGraphics
import Foundation
import Testing
@testable import FitMe

/// Whether a photo of the user will do, from what Vision found: every rule, without a photo of anyone.
struct BodyPhotoCheckTests {
    /// One person, facing the camera, head to feet, sharp.
    private var good: BodyPhotoFindings {
        BodyPhotoFindings(
            people: 1,
            faces: 1,
            joints: Set(BodyPhotoFindings.Joint.allCases),
            shoulders: .init(left: CGPoint(x: 0.6, y: 0.75), right: CGPoint(x: 0.4, y: 0.75)),
            sharpness: 300,
            pixelWidth: 1152,
            pixelHeight: 1536
        )
    }

    private func verdict(_ change: (inout BodyPhotoFindings) -> Void) -> BodyPhotoVerdict {
        var found = good
        change(&found)
        return BodyPhotoCheck.verdict(found)
    }

    @Test func aGoodPhotoPassesWithNothingToSay() {
        #expect(BodyPhotoCheck.verdict(good) == .ok(warnings: []))
    }

    @Test func notOnePersonIsARetake() {
        #expect(verdict { $0.people = 0 } == .retake(.noOne))
        #expect(verdict { $0.people = 2 } == .retake(.severalPeople))
        #expect(verdict { $0.faces = 2 } == .retake(.severalPeople))
    }

    @Test func noFaceIsARetake() {
        #expect(verdict { $0.faces = 0 } == .retake(.noFace))
    }

    @Test(arguments: [
        BodyPhotoFindings.Joint.nose, .leftShoulder, .rightShoulder, .leftHip, .rightHip,
    ])
    func aMissingPartOfTheBodyDownToTheHipsIsARetake(joint: BodyPhotoFindings.Joint) {
        #expect(verdict { $0.joints?.remove(joint) } == .retake(.bodyCutOff))
    }

    @Test func aLandscapeOrSmallPhotoIsARetake() {
        #expect(verdict { ($0.pixelWidth, $0.pixelHeight) = (1536, 1152) } == .retake(.landscape))
        #expect(verdict { ($0.pixelWidth, $0.pixelHeight) = (1200, 1200) } == .retake(.landscape))
        #expect(verdict { ($0.pixelWidth, $0.pixelHeight) = (749, 999) } == .retake(.tooSmall))
        #expect(verdict { ($0.pixelWidth, $0.pixelHeight) = (750, 1000) } == .ok(warnings: []))
    }

    @Test(arguments: [BodyPhotoFindings.Joint.leftAnkle, .rightAnkle])
    func aMissingAnkleOnlyWarns(joint: BodyPhotoFindings.Joint) {
        #expect(verdict { $0.joints?.remove(joint) } == .ok(warnings: [.feetCutOff]))
    }

    @Test func aBlurryPhotoOnlyWarns() {
        #expect(verdict { $0.sharpness = BodyPhotoCheck.blurryBelow - 1 } == .ok(warnings: [.blurry]))
        #expect(verdict { $0.sharpness = BodyPhotoCheck.blurryBelow } == .ok(warnings: []))
    }

    @Test func shouldersThatAreNotLevelOnlyWarn() {
        // 0.2 across; one shoulder higher by 0.05 is a quarter of that: tilted, or turned.
        #expect(verdict { $0.shoulders?.left.y = 0.80 } == .ok(warnings: [.notFacing]))
        #expect(verdict { $0.shoulders?.left.y = 0.78 } == .ok(warnings: []))
        // Side on: the shoulders nearly one behind the other.
        #expect(verdict {
            $0.shoulders = .init(left: CGPoint(x: 0.5, y: 0.75), right: CGPoint(x: 0.5, y: 0.75))
        } == .ok(warnings: [.notFacing]))
    }

    /// The Simulator can't measure the pose: the rules that need it are skipped, and every other rule still holds.
    @Test func withThePoseNotMeasuredOnlyTheOtherRulesApply() {
        func unmeasured(_ change: (inout BodyPhotoFindings) -> Void = { _ in }) -> BodyPhotoVerdict {
            verdict {
                $0.joints = nil
                $0.shoulders = nil
                change(&$0)
            }
        }

        #expect(unmeasured() == .ok(warnings: []), "no body, feet or facing rule without a pose")
        #expect(unmeasured { $0.sharpness = 5 } == .ok(warnings: [.blurry]))
        #expect(unmeasured { $0.people = 0 } == .retake(.noOne))
        #expect(unmeasured { $0.people = 2 } == .retake(.severalPeople))
        #expect(unmeasured { $0.faces = 0 } == .retake(.noFace))
        #expect(unmeasured { ($0.pixelWidth, $0.pixelHeight) = (1536, 1152) } == .retake(.landscape))
        #expect(unmeasured { ($0.pixelWidth, $0.pixelHeight) = (749, 999) } == .retake(.tooSmall))
        // Measured, with nothing found, is another thing: the body doesn't show.
        #expect(verdict { $0.joints = [] } == .retake(.bodyCutOff))
    }

    @Test func everyWarningIsGivenTogetherInOrder() {
        #expect(verdict {
            $0.joints?.remove(.leftAnkle)
            $0.sharpness = 5
            $0.shoulders?.right.y = 0.9
        } == .ok(warnings: [.feetCutOff, .blurry, .notFacing]))
    }

    /// The words the owner gave, and the others in the same voice: short, what to do, no "please".
    @Test func theWordsSayWhatToDo() {
        #expect(BodyPhotoProblem.bodyCutOff.message == "Step back so more of you shows.")
        #expect(BodyPhotoWarning.feetCutOff.message == "Your feet are cut off: the shoes will be guessed.")
        let problems: [BodyPhotoProblem] = [.landscape, .tooSmall, .noOne, .severalPeople, .noFace, .bodyCutOff]
        let warnings: [BodyPhotoWarning] = [.feetCutOff, .blurry, .notFacing]
        for message in problems.map(\.message) + warnings.map(\.message) {
            #expect(!message.isEmpty)
            #expect(!message.localizedCaseInsensitiveContains("please"))
            #expect(message.hasSuffix("."))
        }
    }

    // MARK: Sharpness

    @Test func sharpEdgesMeasureHigherThanTheSamePictureBlurred() {
        let sharp = TryOnFixtures.image(width: 600, height: 800)
        // The same picture from a tenth of its pixels: every edge spread over ten.
        let small = TryOnFixtures.image(width: 60, height: 80)
        let flat = TryOnFixtures.image(width: 600, height: 800, color: .white)

        #expect(BodyPhotoSharpness.measure(sharp) > 0)
        #expect(BodyPhotoSharpness.measure(flat) == 0, "white on white has no edge")
        #expect(BodyPhotoSharpness.measure(sharp) > 2 * BodyPhotoSharpness.measure(small))
    }

    // MARK: The reader

    /// Vision itself, on a picture with no one in it: no person and no face. In the Simulator, where these tests
    /// run, the pose can't be set up and comes back "not measured"; photos of people are the staging runner's to
    /// try on the Mac, never the repository's.
    @Test func theReaderFindsNoOneInAPictureWithoutAPerson() throws {
        let picture = try ImagePipeline.encode(TryOnFixtures.image(width: 900, height: 1200), as: .jpeg)

        let found = try VisionBodyPhotoReader.read(picture)

        #expect(found.people == 0)
        #expect(found.faces == 0)
        #expect(found.joints == nil || found.joints == [])
        #expect(found.shoulders == nil)
        #expect((found.pixelWidth, found.pixelHeight) == (900, 1200))
        #expect(BodyPhotoCheck.verdict(found) == .retake(.noOne))
    }
}
