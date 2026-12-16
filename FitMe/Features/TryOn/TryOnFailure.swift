import Foundation

/// What the screen says when a try-on gives no picture, and the one thing it offers to do about it.
struct TryOnFailure: Equatable {
    enum Action: Equatable {
        case tryAgain
        /// To the photo screen.
        case addPhoto
        /// To Settings, where Use AI is turned on.
        case openSettings
    }

    /// There is no photo of the user to draw from.
    struct NoPhotoOfUser: Error {}

    /// A piece's picture may not be sent: there's no cutout of it, a face shows in it, or the face check gave no
    /// answer. A studio photo shows the piece alone.
    struct UnusablePiece: Error {
        let name: String
    }

    let message: String
    let action: Action?

    static let couldNotMakeIt = "Couldn't make it this time."

    static func couldNotMake(_ action: Action?) -> TryOnFailure {
        TryOnFailure(message: couldNotMakeIt, action: action)
    }

    init(message: String, action: Action?) {
        self.message = message
        self.action = action
    }

    /// Whether the attempt is asked again after `error`. Only a clear end lets it go: after an unclear one (no
    /// connection, a reply that can't be read, the proxy failing) a picture may have been drawn and counted, and the
    /// proxy holds it for this attempt alone.
    static func keepsAttempt(_ error: TryOnError) -> Bool {
        switch error {
        case .stillMaking, .noConnection, .unreadable, .photoLocked, .consentNeeded: true
        case let .failed(status, _): status >= 500
        case .rejected, .unchecked, .noPicture, .gone, .photoChanged, .monthUsed, .busyToday, .paused, .unavailable:
            false
        }
    }

    /// What a try-on that was sent, or stopped right before, ended with. `now` and `locale` say when this month's
    /// try-ons come back.
    init(_ error: TryOnError, now: Date, locale: Locale) {
        switch error {
        case .rejected:
            self.init(message: "That one didn't come out right.", action: .tryAgain)
        case .unchecked, .noPicture, .gone, .photoChanged, .unreadable, .photoLocked, .stillMaking:
            self = .couldNotMake(.tryAgain)
        // A 4xx says the request itself is wrong (too large, say): it would fail the same way again.
        case let .failed(status, _):
            self = .couldNotMake(status >= 500 ? .tryAgain : nil)
        case .monthUsed:
            let date = Self.nextMonth(after: now, locale: locale)
            self.init(
                message: "You've used this month's \(TryOnModel.monthly) try-ons. More on \(date).",
                action: nil
            )
        case .busyToday:
            self.init(message: "Try-on is busy today. Try again tomorrow.", action: nil)
        case .noConnection:
            self.init(message: "No connection.", action: .tryAgain)
        case .paused:
            self.init(message: "FitMe's AI is paused for now. Try again later.", action: nil)
        case .consentNeeded:
            self.init(
                message: "Try-on needs Use AI on. Turn it on in Settings, under AI and privacy.",
                action: .openSettings
            )
        case .unavailable:
            self.init(message: "Try-on isn't available right now.", action: nil)
        }
    }

    /// Why a try-on wasn't sent at all.
    static func notStarted(_ error: any Error) -> TryOnFailure {
        switch error {
        case is NoPhotoOfUser:
            TryOnFailure(message: "Add your photo first.", action: .addPhoto)
        case let TryOnRequestError.noPhoto(_, name):
            unusable(name)
        case let piece as UnusablePiece:
            unusable(piece.name)
        // Too many pieces, or too large to send: it would be so again.
        default:
            .couldNotMake(nil)
        }
    }

    private static func unusable(_ name: String) -> TryOnFailure {
        TryOnFailure(
            message: "The photo of the \(name.lowercased()) can't be used. Make a studio photo of it first.",
            action: nil
        )
    }

    /// "1 January": the first day of the month after `now`. The proxy counts by UTC months, so the day is worked out
    /// and said in UTC, or the evening of the 31st somewhere west would read "31 December".
    static func nextMonth(after now: Date, locale: Locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let month = calendar.dateInterval(of: .month, for: now)?.end ?? now
        return month.formatted(Date.FormatStyle(locale: locale, timeZone: .gmt).day().month(.wide))
    }
}
