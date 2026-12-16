import Foundation
import Testing
@testable import FitMe

/// Try-on sends a photo of the user: its permission is its own question's alone. The explanation's Continue, which
/// turns everything else on (2026-12-10), never answers it.
@MainActor
struct TryOnConsentTests {
    @Test func theFirstExplanationsContinueLeavesTryOnUnasked() {
        let store = ConsentBox(.notAsked)
        let model = AIConsentModel(store: store)
        #expect(model.owedExplanation == .firstRun)

        model.turnOn()

        #expect((store.value, store.chat, store.studio) == (.allowed, .allowed, .allowed))
        #expect(store.tryOn == .notAsked)
        #expect(model.tryOnConsent == .notAsked)
        #expect(!model.tryOnMaySend)
        #expect(!store.tryOnMaySend)
    }

    @Test func theUpdatesContinueAndNotNowLeaveTryOnUnasked() {
        let continued = ConsentBox(.allowed)
        let model = AIConsentModel(store: continued)
        #expect(model.owedExplanation == .update)
        model.answerUnasked(allowed: true)
        #expect((continued.chat, continued.studio) == (.allowed, .allowed))
        #expect(continued.tryOn == .notAsked)

        let notNow = ConsentBox(.allowed)
        AIConsentModel(store: notNow).answerUnasked(allowed: false)
        #expect((notNow.chat, notNow.studio) == (.declined, .declined))
        #expect(notNow.tryOn == .notAsked)
    }

    /// Everything else answered, try-on never asked: no explanation is owed, and nothing counts as unasked.
    @Test func anUnaskedTryOnOwesNoExplanation() {
        let model = AIConsentModel(store: ConsentBox(.allowed, chat: .allowed, studio: .declined, tryOn: .notAsked))

        #expect(model.owedExplanation == nil)
        #expect(!model.isAnyFeatureUnasked)
        #expect(!model.hasUnansweredFeatures)
    }

    @Test func itsOwnAnswerIsKeptAndNeedsClaude() {
        let store = ConsentBox(.allowed, chat: .allowed, studio: .allowed)
        let model = AIConsentModel(store: store)

        model.answerTryOn(allowed: true)
        #expect(store.tryOn == .allowed)
        #expect(model.tryOnMaySend)
        #expect(store.tryOnMaySend)
        #expect(AIConsentModel(store: store).tryOnConsent == .allowed)

        model.answer(allowed: false)
        #expect(!model.tryOnMaySend, "Claude checks every try-on: none without it")
        #expect(!store.tryOnMaySend)
        #expect(store.tryOn == .allowed, "its own answer is kept for when Claude comes back")
    }

    /// A no stays a no: Claude turned back on, with the explanation's Continue, doesn't turn try-on on.
    @Test func aNoOutlivesContinue() {
        let store = ConsentBox(.declined, tryOn: .declined)
        let model = AIConsentModel(store: store)

        model.turnOn()

        #expect(store.value == .allowed)
        #expect(store.tryOn == .declined)
        #expect(!model.tryOnMaySend)
    }

    @Test func storedUnderItsOwnKey() {
        let suite = "TryOnConsentTests-\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let store = UserDefaultsAIConsent(suiteName: suite)
        #expect(store.readTryOn() == .notAsked)

        store.write(.allowed)
        store.writeChat(.allowed)
        store.writeStudio(.allowed)
        #expect(store.readTryOn() == .notAsked, "no other answer is try-on's")

        store.writeTryOn(.allowed)
        #expect(UserDefaults(suiteName: suite)?.string(forKey: "tryOnConsent") == "allowed")
        #expect(UserDefaultsAIConsent(suiteName: suite).tryOnMaySend)
        store.writeTryOn(.declined)
        #expect(store.readTryOn() == .declined)
        #expect(!store.tryOnMaySend)
    }
}
