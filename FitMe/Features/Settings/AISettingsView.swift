import os
import SwiftUI

/// The AI switches, one page in from Settings: Claude, the chat and studio photos each keep their own answer, but most
/// people only need the first (the owner, 2026-12-10: "A regular user wont understand it and will get overwhelmed").
struct AISettingsView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(AIConsentModel.self) private var consent
    @Environment(CaptureModel.self) private var capture
    /// Holds the API key for a build that uses one; nil until Settings has made it.
    let settings: SettingsModel?
    @State private var isExplaining = false
    @State private var isAskingTryOn = false
    @State private var hasBodyPhoto = false
    @State private var hasAnythingOfPhoto = false
    @State private var isConfirmingDelete = false
    @State private var deleteFailed = false

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle(isOn: Binding(get: { consent.isAllowed }, set: switchAI)) {
                        switchLabel(
                            "Use AI",
                            "Claude, Anthropic's AI, fills in the details of clothes you add or check before you buy, "
                                + "and powers the stylist. Off, you fill in the details yourself; outfit suggestions "
                                + "still work."
                        )
                    }
                    // Its own answer, kept while AI is off: on again, the chat is as it was.
                    Toggle(isOn: Binding(
                        get: { consent.chatMaySend },
                        set: { consent.answerChat(allowed: $0) }
                    )) {
                        switchLabel(
                            "Stylist chat",
                            "What you write, the conversation so far and any photos you attach go to Claude."
                        )
                    }
                    .disabled(!consent.isAllowed)
                    if dependencies.studio != nil {
                        studio
                    }
                }
                if dependencies.showsTryOn {
                    tryOn
                }
                if let usage = dependencies.aiUsage {
                    Section {
                        NavigationLink {
                            AIUsageView(model: AIUsageModel(
                                source: usage,
                                consent: dependencies.aiConsent,
                                showsTryOn: dependencies.showsTryOn
                            ))
                        } label: {
                            switchLabel("Your AI this month", "Usage on this device")
                        }
                    }
                }
                Section {
                    Link("Privacy policy", destination: PrivacyLinks.policy)
                }
                switch dependencies.claudeAccess {
                case .ownKey:
                    if let settings {
                        APIKeySection(model: settings)
                    }
                case .unavailable:
                    Section {
                        Text("AI isn't set up in this version. You can still fill in the details by hand.")
                            .foregroundStyle(Theme.inkMuted)
                    }
                case .proxy:
                    EmptyView()
                }
            }
            .editorialRow()
        }
        .editorialCanvas()
        .tint(Theme.terracotta)
        .navigationTitle("AI and privacy")
        .navigationBarTitleDisplayMode(.inline)
        // The chat and studio photos were never asked: Use AI turns them on only through the explanation.
        .sheet(isPresented: $isExplaining) {
            AIExplanationView(kind: .firstRun) {
                consent.answer(sendingWaitingPhotosWith: capture) { $0.turnOn() }
                isExplaining = false
            } onDecline: {
                isExplaining = false
            }
        }
        // Try-on is turned on by its own question's Allow, never by the switch.
        .sheet(isPresented: $isAskingTryOn) {
            TryOnConsentView(canAllow: consent.isAllowed) {
                consent.allowTryOn()
                isAskingTryOn = false
            } onDecline: {
                consent.answerTryOn(allowed: false)
                isAskingTryOn = false
            }
        }
        // Every time the page shows: the photo may have been added or deleted on its own screen.
        .onAppear(perform: readBodyPhoto)
    }

    /// Try-on's own answer, which only its own question gives. Turning it off keeps the photo: deleting it is the
    /// button below.
    private var tryOn: some View {
        Section {
            Toggle(isOn: Binding(get: { consent.tryOnMaySend }, set: switchTryOn)) {
                switchLabel(
                    "Try-on",
                    consent.isAllowed
                        ? "Shows you wearing an outfit. Gemini draws it from your photo and Claude checks it."
                        : "Needs Use AI on: Claude checks every picture."
                )
            }
            .disabled(!consent.isAllowed)
            NavigationLink {
                BodyPhotoView()
            } label: {
                LabeledContent("Your photo", value: hasBodyPhoto ? "Added" : "Not added")
            }
            // Offered while anything of the photo is left, so a delete that stopped half-way can be finished.
            if hasAnythingOfPhoto {
                Button("Delete my photo", role: .destructive) { isConfirmingDelete = true }
                    .deletePhotoConfirmation(isPresented: $isConfirmingDelete, onDelete: deleteBodyPhoto)
            }
            if deleteFailed {
                Text(BodyPhotoModel.couldNotDelete)
                    .font(.footnote)
                    .foregroundStyle(Theme.terracotta)
            }
        }
    }

    private func switchTryOn(_ isOn: Bool) {
        if isOn {
            isAskingTryOn = true
        } else {
            consent.answerTryOn(allowed: false)
        }
    }

    private func deleteBodyPhoto() {
        do {
            try dependencies.bodyPhoto.delete()
            deleteFailed = false
        } catch {
            Logger.tryOn.error("The photo of the user couldn't be deleted: \(String(describing: error))")
            deleteFailed = true
        }
        readBodyPhoto()
    }

    private func readBodyPhoto() {
        hasBodyPhoto = dependencies.bodyPhoto.load() != nil
        hasAnythingOfPhoto = dependencies.bodyPhoto.hasAnything
    }

    /// Its own answer (it's another company's AI), kept while AI is off. Claude finds the piece it's drawn from, so
    /// with AI off it can't be on.
    private var studio: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { consent.studioMaySend },
                set: { allowed in
                    consent.answer(sendingWaitingPhotosWith: capture) { $0.answerStudio(allowed: allowed) }
                }
            )) {
                switchLabel(
                    "Studio photos",
                    consent.isAllowed
                        ? "Each piece you add is drawn again as a clean photo by Gemini, Google's AI, and Claude "
                        + "checks it's the same piece. Off, FitMe cleans up your photos on your iPhone."
                        : "Needs Use AI on: Claude finds the piece in each photo."
                )
            }
            .disabled(!consent.isAllowed)
            AddClothesExample(showsStudio: true)
                .padding(.vertical, 4)
        }
    }

    private func switchAI(_ isOn: Bool) {
        if isOn, consent.isAnyFeatureUnasked {
            isExplaining = true
        } else {
            consent.answer(sendingWaitingPhotosWith: capture) { $0.answer(allowed: isOn) }
        }
    }

    private func switchLabel(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }
}

/// For a build that calls Claude with the owner's own key.
private struct APIKeySection: View {
    @Bindable var model: SettingsModel

    var body: some View {
        Section {
            if let hint = model.savedKeyHint {
                LabeledContent("Saved key", value: hint)
                Button("Remove key", role: .destructive, action: model.removeKey)
            }
            SecureField(model.savedKeyHint == nil ? "Paste API key" : "Replace API key", text: $model.apiKeyDraft)
                .textContentType(.password)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            Button("Save key", action: model.saveKey)
                .disabled(!model.canSave)
            if let error = model.errorMessage {
                Text(error).foregroundStyle(Theme.terracotta)
            }
        } header: {
            Text("Claude API key")
        } footer: {
            Text("Used for tagging items and styling advice. Stored only in this device's Keychain.")
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AISettingsView(settings: nil)
    }
    .environment(\.dependencies, .preview())
    .environment(PreviewData.captureModel)
    .environment(AIConsentModel(store: PreviewConsent()))
}
#endif
