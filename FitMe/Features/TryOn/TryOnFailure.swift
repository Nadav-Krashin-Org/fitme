import Foundation

/// What the screen says when a try-on gives no picture: what happened in a few words, why, and what can be done.
struct TryOnFailure: Equatable {
    enum Action: Equatable {
        case tryAgain
        /// To Settings: where Use AI is turned on, and the one place the photo of the user is added or changed
        /// (Nadav, 2026-12-17: "There should be one place where you can add or edit your try on photo, in the
        /// settings where it is now").
        case openSettings
    }

    /// There is no photo of the user to draw from.
    struct NoPhotoOfUser: Error {}

    /// A piece's picture may not be sent: there's no cutout of it, a face shows in it, or the face check gave no
    /// answer. A studio photo shows the piece alone.
    struct UnusablePiece: Error {
        let name: String
    }

    /// An SF Symbol for the card. Decoration: the title says the same.
    let symbol: String
    /// What happened, in a few words.
    let title: String
    let message: String
    /// At most two.
    let actions: [Action]
    /// How many try-ons are left this month, when the answer said.
    var remaining: Int?
    /// The day this month's try-ons come back, when the answer left none: the month is used, or none are left after
    /// this one.
    private(set) var resetsOn: String?

    static let couldNotMakeIt = "Couldn't make it this time."
    static let didNotCount = "This one didn't count."

    static func couldNotMake(_ action: Action?) -> TryOnFailure {
        TryOnFailure(
            symbol: "exclamationmark.triangle",
            title: "No picture",
            message: couldNotMakeIt,
            actions: action.map { [$0] } ?? []
        )
    }

    /// Whether Try again is offered, in the card.
    var canTryAgain: Bool {
        actions.contains(.tryAgain)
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

    /// Whether a "Try again" on a picture that ends in `error` keeps that picture up (`TryOnModel.fallback`). Not when
    /// the error says try-on may no longer use the photo or isn't there: the photo is gone, another, or can't be read,
    /// Use AI is off, or try-on is off on the server.
    static func keepsPicture(after error: TryOnError) -> Bool {
        switch error {
        case .photoChanged, .photoLocked, .consentNeeded, .unavailable: false
        case .rejected, .unchecked, .noPicture, .gone, .unreadable, .stillMaking, .failed, .monthUsed, .busyToday,
             .noConnection, .paused:
            true
        }
    }

    /// What a try-on that was sent, or stopped right before, ended with. `now` and `locale` say when this month's
    /// try-ons come back.
    init(_ error: TryOnError, now: Date, locale: Locale) {
        switch error {
        case let .rejected(findings, counted, remaining):
            self = .refused(findings, counted: counted, remaining: remaining)
        case let .unchecked(remaining):
            self = .couldNotMake(TryOnModel.offersTryAgain(remaining: remaining) ? .tryAgain : nil)
            self.remaining = remaining
        case .noPicture, .gone, .photoChanged, .unreadable, .photoLocked, .stillMaking:
            self = .couldNotMake(.tryAgain)
        // A 4xx says the request itself is wrong (too large, say): it would fail the same way again.
        case let .failed(status, _):
            self = .couldNotMake(status >= 500 ? .tryAgain : nil)
        case .monthUsed:
            let date = Self.nextMonth(after: now, locale: locale)
            self.init(
                symbol: "calendar",
                title: "This month's try-ons are used",
                message: Self.monthUsed(resetsOn: date),
                actions: []
            )
            resetsOn = date
        case .busyToday:
            self.init(
                symbol: "hourglass",
                title: "Busy today",
                message: "Try-on is busy today. Try again tomorrow.",
                actions: []
            )
        case .noConnection:
            self.init(
                symbol: "wifi.slash",
                title: "No connection",
                message: "FitMe couldn't reach its server. Check your connection and try again.",
                actions: [.tryAgain]
            )
        case .paused:
            self.init(
                symbol: "pause.circle",
                title: "Paused",
                message: "FitMe's AI is paused for now. Try again later.",
                actions: []
            )
        case .consentNeeded:
            self.init(
                symbol: "lock",
                title: "Use AI is off",
                message: "Try-on needs Use AI on. Turn it on in Settings, under AI and privacy.",
                actions: [.openSettings]
            )
        case .unavailable:
            self.init(
                symbol: "exclamationmark.triangle",
                title: "Not available",
                message: "Try-on isn't available right now.",
                actions: []
            )
        }
        if remaining == 0 {
            resetsOn = Self.nextMonth(after: now, locale: locale)
        }
    }

    /// Under a picture kept over the failure (`TryOnModel.fallback`): the message, and when this month's try-ons come
    /// back if none are left and the message doesn't say so already.
    var line: String {
        guard let resetsOn, remaining == 0 else { return message }
        return "\(message) \(Self.monthUsed(resetsOn: resetsOn))"
    }

    private static func monthUsed(resetsOn date: String) -> String {
        "You've used this month's \(TryOnModel.monthly) try-ons. More on \(date)."
    }

    init(symbol: String, title: String, message: String, actions: [Action], remaining: Int? = nil) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actions = actions
        self.remaining = remaining
    }

    /// The check refused Google's picture: it showed someone else, or no try-on at all. A piece drawn wrong or left
    /// out is never refused: the proxy shows that picture, with a note under it (`TryOnPictureNote`). One reason is
    /// said, the one that helps most: someone else in the picture first, since a better photo is what helps then.
    /// `counted` false: the proxy gave the month's use back, and the card says so.
    private static func refused(_ findings: [TryOnFinding], counted: Bool?, remaining: Int?) -> TryOnFailure {
        // A refusal that counted can leave none of the month's try-ons: then there's no button, and the message
        // doesn't say to try again.
        let canTryAgain = TryOnModel.offersTryAgain(remaining: remaining)
        var actions: [Action] = canTryAgain ? [.tryAgain] : []
        let tryAgain = canTryAgain ? " Try again." : ""
        let why: String
        if findings.contains(where: { $0.problem == .differentPerson }) {
            why = "The picture didn't look like you, so FitMe didn't show it. " +
                "A photo facing the camera in good light helps: you can change yours in Settings, under AI and privacy."
            actions.append(.openSettings)
        } else if findings.contains(where: { $0.problem == .notATryOn }) {
            why = "Google didn't draw you this time.\(tryAgain)"
        } else {
            why = "Google's picture didn't come out right, so FitMe didn't show it.\(tryAgain)"
        }
        return TryOnFailure(
            symbol: "eye.slash",
            title: "Not shown",
            message: counted == false ? "\(why) \(didNotCount)" : why,
            actions: actions,
            remaining: remaining
        )
    }

    /// Why a try-on wasn't sent at all.
    static func notStarted(_ error: any Error) -> TryOnFailure {
        switch error {
        case is NoPhotoOfUser:
            TryOnFailure(
                symbol: "person.crop.rectangle",
                title: "No photo of you yet",
                message: "Add one in Settings, under AI and privacy.",
                actions: [.openSettings]
            )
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
            symbol: "tshirt",
            title: "A piece can't be sent",
            message: "The photo of the \(name.lowercased()) can't be used. Make a studio photo of it first.",
            actions: []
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
