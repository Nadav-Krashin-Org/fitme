#if STAGING
import UIKit

/// Try-ons for looking at "See it on me" in the Simulator, with no network and no photo of anyone: started with
/// `-FitMeScreenshots -FitMeTryOn <outcome>`, it answers every try-on with that outcome after two seconds.
struct ScreenshotTryOn: TryOnRendering {
    enum Outcome: String, Sendable {
        case picture, rejected, monthUsed, busyToday, noConnection
        /// Still being made, every time it's asked.
        case slow
        /// Try-on allowed, and no photo of the user yet.
        case noPhoto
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

    func render(_: TryOnAttempt, sending: @escaping @Sendable () throws -> Void) async throws -> TryOnPicture {
        try sending()
        try await Task.sleep(for: .seconds(2))
        switch outcome {
        case .picture, .noPhoto:
            return TryOnPicture(image: Self.figure(on: .systemTeal), problems: [], remaining: 27)
        case .rejected: throw TryOnError.rejected(remaining: 27)
        case .monthUsed: throw TryOnError.monthUsed
        case .busyToday: throw TryOnError.busyToday
        case .noConnection: throw TryOnError.noConnection
        case .slow: throw TryOnError.stillMaking
        }
    }

    func received(attempt _: String) async {}

    /// A drawn figure on a plain background, upright and large enough to pass for the photo of the user: the stage's
    /// photo, and in another color the picture a try-on gives.
    static func figure(on background: UIColor) -> Data {
        let size = CGSize(width: 1200, height: 1600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { context in
            background.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIImage(systemName: "figure.stand")?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
                .draw(in: CGRect(x: 350, y: 150, width: 500, height: 1300))
        }
    }
}
#endif
