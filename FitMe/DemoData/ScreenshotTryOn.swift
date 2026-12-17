#if STAGING
import os
import UIKit

/// Try-ons for looking at "See it on me" in the Simulator, with no network and no photo of anyone: started with
/// `-FitMeScreenshots -FitMeTryOn <outcome>`, it answers every try-on with that outcome after two seconds (twelve for
/// `slowPicture`).
struct ScreenshotTryOn: TryOnRendering {
    enum Outcome: String, Sendable {
        case picture, monthUsed, busyToday, noConnection
        /// Refused because Google drew no try-on at all, and given back.
        case rejected
        /// A picture, from a photo whose feet are cut off: the line above the button, and under the photo.
        case feetCutOff
        /// A picture, and the month's last try-on spent on it: no "Try again" on the picture.
        case lastOne
        /// A picture whose first piece came out wrong, the note under it naming the piece. The demo closet has no
        /// studio photos, so the note also says one can help.
        case pieceWrong
        /// Refused because the picture shows someone else: the card that sends to Settings for the photo.
        case differentPerson
        /// Still being made, every time it's asked.
        case slow
        /// A picture, after about twelve seconds instead of two: long enough to close the outfit during the wait and
        /// open it again.
        case slowPicture
        /// Try-on allowed, and no photo of the user yet.
        case noPhoto
        /// A picture each time, each one tinted differently: "Try again" on one shows the next coming in over it.
        case retry
        /// A picture the first time, then refused: "Try again" on the picture brings it back, with the refusal in a
        /// line
        /// under it.
        case retryFails
    }

    static let launchArgument = "-FitMeTryOn"

    /// The outcome asked for at launch, or nil without the argument or with a value that isn't one.
    static func outcome(in arguments: [String] = ProcessInfo.processInfo.arguments) -> Outcome? {
        guard let flag = arguments.firstIndex(of: launchArgument), arguments.indices.contains(flag + 1) else {
            return nil
        }
        return Outcome(rawValue: arguments[flag + 1])
    }

    let outcome: Outcome
    /// How long each try-on takes; nil for the stage's own: two seconds, or twelve for `slowPicture`.
    var pause: Duration?
    /// How many try-ons this stage has answered, for the outcomes that change from one to the next.
    private let answered = OSAllocatedUnfairLock(initialState: 0)

    func render(_: TryOnAttempt, sending: @escaping @Sendable () throws -> Void) async throws -> TryOnPicture {
        try sending()
        try await Task.sleep(for: pause ?? .seconds(outcome == .slowPicture ? 12 : 2))
        let ask = answered.withLock { count in
            count += 1
            return count
        }
        return try Self.answer(outcome, ask: ask)
    }

    /// What the `ask`th try-on (from 1) is answered with.
    private static func answer(_ outcome: Outcome, ask: Int) throws -> TryOnPicture {
        switch outcome {
        case .picture, .noPhoto, .feetCutOff, .slowPicture:
            return TryOnPicture(image: figure(), problems: [], remaining: 27)
        case .retry:
            return TryOnPicture(image: figure(tint: ask), problems: [], remaining: 28 - ask)
        case .retryFails:
            guard ask == 1 else {
                throw TryOnError.rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: false, remaining: 27)
            }
            return TryOnPicture(image: figure(), problems: [], remaining: 27)
        case .lastOne:
            return TryOnPicture(image: figure(), problems: [], remaining: 0)
        case .pieceWrong:
            return TryOnPicture(
                image: figure(),
                problems: ["piece_wrong"],
                remaining: 27,
                findings: [TryOnFinding(problem: .pieceWrong, piece: 1)]
            )
        case .rejected:
            throw TryOnError.rejected(findings: [TryOnFinding(problem: .notATryOn)], counted: false, remaining: 28)
        case .differentPerson:
            throw TryOnError.rejected(findings: [TryOnFinding(problem: .differentPerson)], counted: true, remaining: 27)
        case .monthUsed: throw TryOnError.monthUsed
        case .busyToday: throw TryOnError.busyToday
        case .noConnection: throw TryOnError.noConnection
        case .slow: throw TryOnError.stillMaking
        }
    }

    func received(attempt _: String) async {}

    /// The app's own good example (an invented person, `BodyExampleGood`), drawn large enough to pass for the photo
    /// of the user: the stage's photo, and the picture a try-on gives. A real-looking photo, so the looks of the
    /// result can be judged; never a photo of anyone.
    /// `tint`: a wash of a color of its own over the whole picture, so one try-on's picture can be told from the
    /// next; none by default.
    static func figure(tint: Int? = nil) -> Data {
        let size = CGSize(width: 1200, height: 1600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { context in
            // Under the example, and all there is if the catalog ever lost it: still a photo-sized picture.
            UIColor.systemGray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(named: BodyPhotoMistake.goodPicture)?.draw(in: CGRect(origin: .zero, size: size))
            if let tint {
                UIColor(hue: CGFloat(tint % 5) / 5, saturation: 0.6, brightness: 0.9, alpha: 0.3).setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
    }
}
#endif
