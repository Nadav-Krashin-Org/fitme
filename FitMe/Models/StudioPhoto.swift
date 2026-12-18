import FitEngine
import Foundation

/// Where a piece's studio photo stands. Stored optional: nil is "not tried", which is what every piece added before
/// studio photos reads as, and a new piece whose photo wasn't sent (studio photos off, or not asked yet).
enum StudioState: String, Codable, Sendable {
    /// Sent to be redrawn; the answer hasn't come back.
    case pending
    /// The studio photo is in `studioCutout`.
    case done
    /// It didn't come back, or came back as a different piece; the phone's photo stays. It can be tried again.
    case failed
    /// Nothing to draw from: the piece couldn't be found in the photo.
    case notEligible
    /// Shot too close: the piece fills nearly the whole photo, so nothing was sent on its own. A whole piece cut out
    /// close up keeps its `studioSource`, sent only when the owner asks.
    case tooClose
}

/// Why a piece has no studio photo, as far as the app can tell: it picks the note under the piece. Nil (no kind) is
/// a failure the app knows too little about to say more.
enum StudioFailure: String, Sendable {
    /// The judge found a real difference between the drawing and the piece.
    case mismatch
    /// The judge couldn't tell from the photo (only `insufficient_evidence`, or no reason given).
    case unsure
    /// A drawing came back and passed, but the phone couldn't use it: another background, nothing to cut out, or
    /// something it couldn't read.
    case unusable
    /// The proxy's studio photos or AI are at today's limit.
    case limitToday
    /// This device has used its studio photos for the month.
    case limitMonth
    /// FitMe's AI is paused.
    case paused
    /// Something that may well work on another try: no verdict from the judge, no connection, a busy proxy.
    case unavailable
    /// The drawing was lost: the app quit while it was on its way, or Undo brought back a photo whose drawing had
    /// already been dropped.
    case interrupted
}

/// A draft or a closet piece with a phone photo and, maybe, a studio photo of it. `cutout` is always the one shown
/// (in the closet, collages and the inbox); the other two keep both versions, so the owner can switch.
protocol StudioPhotoHolding: AnyObject {
    var cutout: Data? { get set }
    /// The phone's cutout, kept once a studio photo arrives.
    var originalCutout: Data? { get set }
    var studioCutout: Data? { get set }
    /// What the studio photo is drawn from (`ProcessedPhoto.studioSource`); its fingerprint tells a redraw that
    /// arrives late whether it's still for this photo.
    var studioSource: Data? { get set }
    /// True when `studioSource` is the photo cropped around the piece rather than the piece cut out: then it's looked
    /// at for faces before it's sent, and a redraw's added colors are measured against the crop (`StudioReference`).
    var studioSourceIsCrop: Bool? { get set }
    /// Tagging's `Neckline` for `studioSource` (its raw value), sent with each drawing of it. Kept as text so a
    /// neckline dropped from the set later reads as nil instead of failing the store.
    var studioNeckline: String? { get set }
    var studioState: StudioState? { get set }
    /// Why the last studio photo failed (`StudioFailure`'s raw value), while `studioState` is `.failed`. Kept as text
    /// so a kind dropped from the set later reads as nil instead of failing the store.
    var studioFailure: String? { get set }
    /// True once this try used its one automatic replacement attempt: made at launch for a drawing a build before
    /// attempts lost, or when the proxy says an attempt is gone. Saved before it's sent; another gone answer then fails
    /// the piece instead of drawing (and counting) a third time.
    var studioResent: Bool? { get set }
    /// The current try's `StudioAttempt`, as JSON text; read through `attempt`.
    var studioAttempt: String? { get set }
    /// The piece's colors, as measured from its photo.
    var colors: [StoredColor] { get set }
    /// The colors the phone measured, kept once a studio photo's replaced them; nil while the colors aren't a studio
    /// photo's.
    var phoneColors: [StoredColor]? { get set }
    /// A watch or jewelry judged by its metal: its measured colors mean nothing (`Item.isJudgedByMetal`).
    var isJudgedByMetal: Bool { get }
    /// Set when the photo came from the piece's product page.
    var productURL: URL? { get }
    /// The piece's name, as tagging read it or its owner wrote it; nil before tagging answers. A new studio photo's
    /// colors are read by it (`NamedTint`).
    var pieceName: String? { get }
}

extension StudioPhotoHolding {
    var isShowingStudio: Bool {
        studioCutout != nil && cutout == studioCutout
    }

    /// The neckline sent with the studio photo, when tagging read one.
    var neckline: Neckline? {
        studioNeckline.flatMap(Neckline.init(rawValue:))
    }

    /// Why the studio photo failed, when this build knows the kind.
    var studioFailureKind: StudioFailure? {
        studioFailure.flatMap(StudioFailure.init(rawValue:))
    }

    /// The phone's cutout: the shown one until a studio photo arrives.
    var phoneCutout: Data? {
        originalCutout ?? cutout
    }

    /// A new phone photo: whatever studio photo there was belongs to the old one, and so do its neckline and the
    /// colors measured from it (the caller sets the new photo's).
    func startStudio(
        phoneCutout: Data?,
        source: Data?,
        sourceIsCrop: Bool = false,
        neckline: Neckline? = nil,
        isTooClose: Bool = false
    ) {
        cutout = phoneCutout
        originalCutout = nil
        studioCutout = nil
        studioSource = source
        studioSourceIsCrop = source == nil ? nil : sourceIsCrop
        studioNeckline = source == nil ? nil : neckline?.rawValue
        studioState = isTooClose ? .tooClose : source == nil ? .notEligible : nil
        studioFailure = nil
        studioResent = nil
        studioAttempt = nil
        phoneColors = nil
    }

    /// No studio photo came of it, with why, when the app can tell.
    /// - Parameter keepingAttempt: No answer came, so the proxy may have drawn it: the next try asks for the same
    ///   attempt, which costs nothing if it did.
    func failStudio(_ failure: StudioFailure?, keepingAttempt: Bool = false) {
        studioState = .failed
        studioFailure = failure?.rawValue
        studioResent = nil
        if !keepingAttempt {
            studioAttempt = nil
        }
    }

    /// What's said under a piece with no studio photo, when there's something to say.
    func studioNote(canMake: Bool) -> String? {
        switch studioState {
        case .tooClose where offersStudioPhoto(canMake: canMake):
            "Shot close up, so it wasn't sent for a studio photo on its own."
        case .tooClose: "Too close for a studio photo. Retake it with the whole piece and a little space around it."
        case .failed where offersStudioPhoto(canMake: canMake): Self.failedNote(studioFailureKind)
        default: nil
        }
    }

    /// In the past tense: the reason is kept with the piece, and read long after the limit or the pause has ended.
    private static func failedNote(_ failure: StudioFailure?) -> String {
        switch failure {
        case .mismatch: "The studio photo didn't match your piece, so your photo is kept."
        case .unsure:
            "FitMe couldn't tell if the studio photo showed your piece, so your photo is kept. It works best with the "
                + "whole piece in the picture, on its own."
        case .unusable: "The studio photo didn't come out clean, so your photo is kept."
        case .limitToday: "Studio photos were at the day's limit, so your photo is kept."
        case .limitMonth: "The month's studio photos were used up, so your photo is kept. More come on the 1st."
        case .paused: "Studio photos were paused, so your photo is kept."
        case .unavailable: "The studio wasn't available, so your photo is kept. Try again."
        case .interrupted: "The studio photo wasn't finished. Your photo is kept."
        case nil: "Couldn't make a studio photo. Your photo is kept."
        }
    }

    /// Whether the owner can ask for a studio photo: there's something to draw from, it isn't being drawn or drawn
    /// already, and this build can draw. A close-up's source is sent only this way.
    func offersStudioPhoto(canMake: Bool) -> Bool {
        guard canMake, studioCutout == nil, studioSource != nil else { return false }
        return studioState == nil || studioState == .failed || studioState == .tooClose
    }

    /// The studio photo arrived and passed its check: shown from now on, with the phone's kept.
    func acceptStudio(_ studio: Data) {
        originalCutout = phoneCutout
        studioCutout = studio
        cutout = studio
        studioState = .done
        studioFailure = nil
        studioResent = nil
        studioAttempt = nil
    }

    /// A kept studio photo's colors, measured from its cut-out: it shows the piece alone, where the phone's photo
    /// may have held what was worn with it. The phone's are kept, once: a second studio photo doesn't replace them.
    /// Nothing changes for an empty measurement or a piece judged by its metal.
    func takeStudioColors(_ studio: [ItemColor]) {
        guard !studio.isEmpty, !isJudgedByMetal else { return }
        if phoneColors == nil {
            phoneColors = colors
        }
        colors = studio.map(StoredColor.init)
    }

    /// A source that may never be sent (a crop that may show a face): dropped, and no studio photo offered for it.
    func dropStudioSource() {
        studioSource = nil
        studioSourceIsCrop = nil
        studioNeckline = nil
        studioState = .notEligible
        studioFailure = nil
        studioResent = nil
        studioAttempt = nil
    }

    /// Switches between the studio photo and the phone's.
    func showStudio(_ shows: Bool) {
        guard let studio = studioCutout, let phone = originalCutout else { return }
        cutout = shows ? studio : phone
    }

    /// Copies every studio field from `other`: a draft becoming a closet piece, or Undo.
    func takeStudio(from other: StudioPhotos) {
        cutout = other.cutout
        originalCutout = other.originalCutout
        studioCutout = other.studioCutout
        studioSource = other.studioSource
        studioSourceIsCrop = other.studioSourceIsCrop
        studioNeckline = other.studioNeckline
        studioState = other.studioState
        studioFailure = other.studioFailure
        studioResent = other.studioResent
        studioAttempt = other.studioAttempt
        phoneColors = other.phoneColors
    }

    var studioPhotos: StudioPhotos {
        StudioPhotos(
            cutout: cutout,
            originalCutout: originalCutout,
            studioCutout: studioCutout,
            studioSource: studioSource,
            studioSourceIsCrop: studioSourceIsCrop,
            studioNeckline: studioNeckline,
            studioState: studioState,
            studioFailure: studioFailure,
            studioResent: studioResent,
            studioAttempt: studioAttempt,
            phoneColors: phoneColors
        )
    }
}

/// The studio fields as a value: what Undo puts back, and what a draft hands its closet piece.
struct StudioPhotos {
    let cutout: Data?
    let originalCutout: Data?
    let studioCutout: Data?
    let studioSource: Data?
    let studioSourceIsCrop: Bool?
    let studioNeckline: String?
    let studioState: StudioState?
    let studioFailure: String?
    let studioResent: Bool?
    let studioAttempt: String?
    let phoneColors: [StoredColor]?
}
