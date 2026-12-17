import Foundation
import Observation

/// Whether the user lets FitMe send photos and closet details to Claude, Anthropic's AI. App Review guideline
/// 5.1.2(i): apps must say what personal data goes to a third-party AI, and get permission before sending it.
enum AIConsent: String, Sendable {
    case notAsked
    case allowed
    case declined
}

/// The general permission, and the stylist chat's own: the chat sends more (what the user writes, and photos that
/// may show them), so it has its own switch. Studio photos send photos of clothes to another company's AI
/// (Google's), so they have their own too. A no to either outlives any later yes to Claude. Try-on sends a photo of the
/// user, face and body, to both companies: it has its own answer too, and unlike the others nothing gives it but its
/// own question.
protocol AIConsentStoring: Sendable {
    func read() -> AIConsent
    func write(_ consent: AIConsent)
    func readChat() -> AIConsent
    func writeChat(_ consent: AIConsent)
    func readStudio() -> AIConsent
    func writeStudio(_ consent: AIConsent)
    func readTryOn() -> AIConsent
    func writeTryOn(_ consent: AIConsent)
}

extension AIConsentStoring {
    /// Claude checks every try-on, so it needs Claude on as well as its own yes. Every try-on send checks this.
    var tryOnMaySend: Bool {
        read() == .allowed && readTryOn() == .allowed
    }

    /// A studio photo is drawn from the piece Claude found in the photo (its box), so it needs Claude on as well as
    /// its own yes. Every studio send checks this.
    var studioMaySend: Bool {
        read() == .allowed && readStudio() == .allowed
    }
}

/// The choice in UserDefaults (the standard suite unless a test passes its own).
struct UserDefaultsAIConsent: AIConsentStoring {
    static let key = "aiConsent"
    static let chatKey = "chatConsent"
    /// The studio answer under the question that names the Claude check (2026-12-05). A new key, so an answer to the
    /// question before it isn't taken for one to this.
    static let studioKey = "studioConsentWithCheck"
    /// The answer to the studio question before the Claude check: a no stays a no, a yes is asked again.
    static let earlierStudioKey = "studioConsent"
    static let tryOnKey = "tryOnConsent"
    var suiteName: String?

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    func read() -> AIConsent {
        defaults.string(forKey: Self.key).flatMap(AIConsent.init(rawValue:)) ?? .notAsked
    }

    func write(_ consent: AIConsent) {
        defaults.set(consent.rawValue, forKey: Self.key)
    }

    func readChat() -> AIConsent {
        defaults.string(forKey: Self.chatKey).flatMap(AIConsent.init(rawValue:)) ?? .notAsked
    }

    func writeChat(_ consent: AIConsent) {
        defaults.set(consent.rawValue, forKey: Self.chatKey)
    }

    func readStudio() -> AIConsent {
        if let answer = defaults.string(forKey: Self.studioKey).flatMap(AIConsent.init(rawValue:)) {
            return answer
        }
        return defaults.string(forKey: Self.earlierStudioKey) == AIConsent.declined.rawValue ? .declined : .notAsked
    }

    func writeStudio(_ consent: AIConsent) {
        defaults.set(consent.rawValue, forKey: Self.studioKey)
        // An older build reads only the earlier key: a no given here must stop it sending too, if it's installed over
        // this one. A yes isn't copied there: it was given to this build's question.
        if consent == .declined {
            defaults.set(consent.rawValue, forKey: Self.earlierStudioKey)
        }
    }

    func readTryOn() -> AIConsent {
        defaults.string(forKey: Self.tryOnKey).flatMap(AIConsent.init(rawValue:)) ?? .notAsked
    }

    func writeTryOn(_ consent: AIConsent) {
        defaults.set(consent.rawValue, forKey: Self.tryOnKey)
    }
}

/// The choices as the UI sees them. One explanation turns Claude, the chat and studio photos on at once (the owner,
/// 2026-12-10: "everything is on by default"); each is changeable in Settings, under AI and privacy. Try-on is the
/// exception, on purpose: it sends a photo of the user, so the explanation's Continue never answers it, and it is
/// never among the features an explanation is owed for.
@MainActor
@Observable
final class AIConsentModel {
    private(set) var consent: AIConsent
    /// Kept when Claude is turned off, so turning it on again brings the chat back as it was.
    private(set) var chatConsent: AIConsent
    private(set) var studioConsent: AIConsent
    /// Answered only by `answerTryOn`, from try-on's own question.
    private(set) var tryOnConsent: AIConsent
    private let store: any AIConsentStoring

    init(store: any AIConsentStoring) {
        self.store = store
        consent = store.read()
        chatConsent = store.readChat()
        studioConsent = store.readStudio()
        tryOnConsent = store.readTryOn()
    }

    /// Claude on, and try-on allowed (see `AIConsentStoring.tryOnMaySend`).
    var tryOnMaySend: Bool {
        isAllowed && tryOnConsent == .allowed
    }

    func answerTryOn(allowed: Bool) {
        tryOnConsent = allowed ? .allowed : .declined
        store.writeTryOn(tryOnConsent)
    }

    /// "Allow try-on" on its own question. With Claude off it answers nothing: Claude checks every picture, and this
    /// button turns on neither.
    func allowTryOn() {
        guard isAllowed else { return }
        answerTryOn(allowed: true)
    }

    var isStudioAllowed: Bool {
        studioConsent == .allowed
    }

    /// Claude on, and studio photos allowed (see `AIConsentStoring.studioMaySend`).
    var studioMaySend: Bool {
        isAllowed && isStudioAllowed
    }

    func answerStudio(allowed: Bool) {
        studioConsent = allowed ? .allowed : .declined
        store.writeStudio(studioConsent)
    }

    /// Whether the chat may send: Claude on, and the chat allowed. `ConsentGatedAccess` checks only the first, so
    /// the chat checks this before it sends.
    var chatMaySend: Bool {
        isAllowed && chatConsent == .allowed
    }

    func answerChat(allowed: Bool) {
        chatConsent = allowed ? .allowed : .declined
        store.writeChat(chatConsent)
    }

    var isAllowed: Bool {
        consent == .allowed
    }

    func answer(allowed: Bool) {
        consent = allowed ? .allowed : .declined
        store.write(consent)
    }

    /// The explanation's Continue: Claude on, and the chat and studio photos on unless they were turned off before. A
    /// no is changed only by its own switch.
    func turnOn() {
        answer(allowed: true)
        answerUnasked(allowed: true)
    }

    /// Claude allowed, but the chat or studio photos never asked: someone who updated from 1.0, which asked them
    /// apart, when they were first used.
    var hasUnansweredFeatures: Bool {
        isAllowed && isAnyFeatureUnasked
    }

    /// The chat or studio photos never asked, whatever Claude's answer. After "Continue without AI" both are: turning
    /// AI on in Settings then shows the explanation first, as its Continue is what turns them on.
    var isAnyFeatureUnasked: Bool {
        chatConsent == .notAsked || studioConsent == .notAsked
    }

    /// Answers the chat and studio photos where they were never asked; an answer already given stays.
    func answerUnasked(allowed: Bool) {
        if chatConsent == .notAsked {
            answerChat(allowed: allowed)
        }
        if studioConsent == .notAsked {
            answerStudio(allowed: allowed)
        }
    }

    /// Which explanation is still owed: the first one while Claude's answer is missing, the one about what's new
    /// while the chat or studio photos are unanswered, or none.
    var owedExplanation: AIExplanation? {
        if consent == .notAsked {
            return .firstRun
        }
        return hasUnansweredFeatures ? .update : nil
    }

    /// The explanation's Continue: a first run turns everything on, the update only what was never asked.
    func accept(_ kind: AIExplanation) {
        switch kind {
        case .firstRun: turnOn()
        case .update: answerUnasked(allowed: true)
        }
    }

    /// The explanation's quiet way out. The update's "Not now" keeps the Claude someone allowed in 1.0.
    func decline(_ kind: AIExplanation) {
        switch kind {
        case .firstRun: answer(allowed: false)
        case .update: answerUnasked(allowed: false)
        }
    }

    /// Gives `answer` (a switch turned in Settings), and says whether it let studio photos be sent where they couldn't
    /// be before: the studio switch on, or Claude on again with studio photos allowed. The photos that waited for it
    /// go then.
    func turnsOnStudio(answering answer: (AIConsentModel) -> Void) -> Bool {
        let couldSend = studioMaySend
        answer(self)
        return !couldSend && studioMaySend
    }
}

/// The two versions of the AI explanation: a first run's, and the one for someone who updated from 1.0 (Claude
/// allowed, the chat and studio photos never asked).
enum AIExplanation: Identifiable {
    case firstRun
    case update

    var id: Self {
        self
    }

    /// The version onboarding's AI step shows: the update's to someone who allowed Claude in 1.0 and is sent back to
    /// the step, so its way out can't turn Claude off; the first run's otherwise, also to someone who came Back to
    /// the step with nothing owed.
    static func onOnboarding(owed: AIExplanation?) -> AIExplanation {
        owed ?? .firstRun
    }
}

/// Lets a Claude request through only once the user has allowed it, whatever route it takes.
struct ConsentGatedAccess: ClaudeAccess {
    let inner: any ClaudeAccess
    let consent: any AIConsentStoring

    var endpoint: URL {
        inner.endpoint
    }

    func headers(for body: Data) async throws -> [String: String] {
        guard consent.read() == .allowed else { throw ClaudeError.consentNeeded }
        return try await inner.headers(for: body)
    }

    func headers(for body: Data, checking mayGoOn: @escaping @Sendable () throws -> Void) async throws
        -> [String: String] {
        guard consent.read() == .allowed else { throw ClaudeError.consentNeeded }
        return try await inner.headers(for: body, checking: mayGoOn)
    }

    func forgetDevice(rejected: [String: String]) async -> Bool {
        await inner.forgetDevice(rejected: rejected)
    }
}

/// Where FitMe's privacy policy and support page live (GitHub Pages, built from `site/`).
enum PrivacyLinks {
    // Statically valid literals; cannot fail.
    static let policy = URL(string: "https://nadav-krashin-org.github.io/fitme/privacy.html")!
    static let support = URL(string: "https://nadav-krashin-org.github.io/fitme/support.html")!
}
