import FitEngine
import Foundation
import Observation
import os
import SwiftData
import UIKit

/// The stylist chat's one conversation: what's stored, what's sent, and what's waiting. One message at a time: while
/// one waits for its answer, or failed and is still there, nothing else is sent.
@MainActor
@Observable
final class ChatModel {
    /// The most a message may say; the screen stops typing here.
    static let maxLength = 2000
    /// The earlier exchanges sent with a message.
    static let historyLength = 10
    /// The most photos one message carries: the proxy's limit for a chat request, which four photos at
    /// `ChatPhoto.maxBytes` fit in.
    static let maxPhotos = 4

    /// The conversation, oldest first.
    private(set) var messages: [ChatMessage] = []
    private(set) var isWaiting = false
    /// Why the last send, retry or photo didn't work; nil once something newer is under way.
    private(set) var failure: ChatFailure?
    /// What the user is writing. Kept here, not on the screen: it stays until the message is stored, and goes with
    /// the conversation on "New chat".
    var draft = ""
    /// The photos for the next message, in the order picked; some may still be preparing.
    private(set) var attachments: [ChatAttachment] = []

    private let context: ModelContext
    private let stylist: any StylistChat
    private let consent: AIConsentModel
    private let now: () -> Date
    /// Counts conversations: "New chat" raises it, so an answer that arrives for a cleared one is dropped.
    private var conversation = 0
    /// The request for the turn on its way, so "New chat" can stop it before a deleted message is sent.
    private var turnInFlight: Task<ChatReply, any Error>?

    init(
        context: ModelContext,
        stylist: any StylistChat,
        consent: AIConsentModel,
        now: @escaping () -> Date = { .now }
    ) {
        self.context = context
        self.stylist = stylist
        self.consent = consent
        self.now = now
        reload()
    }

    /// The user's last message, when it has no answer and none is on its way: it failed, or the app closed while it
    /// waited. It can be sent again or removed.
    var pending: ChatMessage? {
        guard !isWaiting, let last = messages.last, last.author == .user else { return nil }
        return last
    }

    /// What to say under the pending message.
    var pendingFailure: ChatFailure? {
        pending.map { _ in failure ?? .notSent }
    }

    /// Not while a photo is being prepared: the message would go without it.
    var canSend: Bool {
        consent.chatMaySend && !isWaiting && pending == nil && !isPreparingPhoto
    }

    var isPreparingPhoto: Bool {
        attachments.contains { $0.photo == nil }
    }

    /// How many more photos the next message can carry.
    var photosLeft: Int {
        Self.maxPhotos - attachments.count
    }

    /// Another photo can be picked, also while others are still preparing: each keeps the place it was picked in.
    var canAttach: Bool {
        consent.chatMaySend && !isWaiting && pending == nil && photosLeft > 0
    }

    var hasDraftToSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachments.isEmpty
    }

    /// Whether Retry is offered: there's a pending message, and sending it again can help.
    var canRetry: Bool {
        consent.chatMaySend && pendingFailure?.canRetry == true
    }

    // MARK: Sending

    /// Sends what's written, with the photos attached. Both are cleared once the message is stored, and only then:
    /// a message that couldn't be stored is still there to send.
    func sendDraft(brief: ChatBrief) async {
        await send(draft, photos: attachments.compactMap(\.photo), brief: brief) {
            draft = ""
            attachments = []
        }
    }

    /// Stores the user's message, then asks the stylist. `text` is trimmed and cut at `maxLength`; `photos` are
    /// prepared by `ChatPhoto`, at most `maxPhotos`. `onStored` runs once the message is kept, before the stylist
    /// is asked.
    func send(_ text: String, photos: [Data], brief: ChatBrief, onStored: () -> Void = {}) async {
        let words = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLength))
        guard canSend, !words.isEmpty || !photos.isEmpty, photos.count <= Self.maxPhotos else { return }
        let message = ChatMessage(order: nextOrder, author: .user, text: words, photos: photos, createdAt: now())
        context.insert(message)
        guard save() else { return }
        onStored()
        reload()
        await ask(about: message, brief: brief)
    }

    /// Sends the pending message again, as it is: it isn't stored twice. With the closet as it is now. Not when the
    /// same message would fail the same way (`ChatFailure.canRetry`).
    func retry(brief: ChatBrief) async {
        guard canRetry, let message = pending else { return }
        await ask(about: message, brief: brief)
    }

    func removePending() {
        guard let message = pending else { return }
        context.delete(message)
        failure = nil
        _ = save()
        reload()
    }

    /// "New chat": deletes every message and its photos, and the photos attached or still preparing. An answer
    /// still on its way is dropped when it arrives.
    func clear() {
        turnInFlight?.cancel()
        turnInFlight = nil
        conversation += 1
        isWaiting = false
        failure = nil
        draft = ""
        attachments = []
        for message in messages {
            context.delete(message)
        }
        _ = save()
        reload()
    }

    private func ask(about message: ChatMessage, brief: ChatBrief) async {
        let asked = conversation
        isWaiting = true
        failure = nil
        let history = Self.history(before: message, in: messages)
        let ordered = ChatBrief(
            closet: Self.ordered(brief.closet),
            preferences: brief.preferences,
            temperatureFeel: brief.temperatureFeel,
            temperatureUnit: brief.temperatureUnit,
            weather: brief.weather,
            today: brief.today
        )
        let (text, photos, stylist) = (message.text, message.photos, stylist)
        let turn = Task { try await stylist.reply(to: text, photos: photos, history: history, brief: ordered) }
        turnInFlight = turn
        do {
            let reply = try await turn.value
            guard asked == conversation else { return }
            turnInFlight = nil
            store(reply, to: message)
        } catch {
            // Cancelled by "New chat": the conversation is gone, and there's nothing to show.
            guard asked == conversation else { return }
            turnInFlight = nil
            Logger.chat.error("The stylist didn't answer: \(String(describing: error))")
            if case let StylistChatError.unreadableAnswer(reason) = error {
                // Holds no content, so it can be read on a device, where the line above shows as <private>.
                Logger.chat.error("Unreadable answer: \(reason.summary, privacy: .public)")
            }
            failure = ChatFailure(error)
        }
        isWaiting = false
    }

    /// The answer, and the photos' description on the message it answers. If they can't be stored, the message is
    /// left pending and says so: an answer that won't be there next time isn't shown.
    private func store(_ reply: ChatReply, to message: ChatMessage) {
        let answer = ChatMessage(order: nextOrder, author: .stylist, text: reply.text, createdAt: now())
        answer.outfits = reply.outfits.map(StoredChatOutfit.init)
        message.photoDescription = reply.photoDescription
        context.insert(answer)
        guard save() else { return }
        reload()
    }

    // MARK: The photos

    /// Attaches the photos picked together, in the order picked. Each takes its place as soon as it's picked and
    /// fills it when prepared, so a photo slow to arrive from iCloud keeps its place when a later one is ready
    /// first. Those beyond `maxPhotos` are left out. One that can't be prepared gives its place back and the user
    /// is told; one ready after it was removed, or the conversation was cleared, is dropped.
    func attach(_ prepares: [@MainActor () async throws -> Data]) async {
        let places = prepares.prefix(photosLeft).map { _ in ChatAttachment(id: UUID()) }
        guard canAttach, !places.isEmpty else { return }
        attachments += places
        failure = nil
        await withTaskGroup { group in
            for (place, prepare) in zip(places, prepares) {
                group.addTask { await self.fill(place.id, with: prepare) }
            }
        }
    }

    private func fill(_ id: UUID, with prepare: @MainActor () async throws -> Data) async {
        do {
            let photo = try await prepare()
            guard let index = attachments.firstIndex(where: { $0.id == id }) else { return }
            attachments[index].photo = photo
            attachments[index].preview = UIImage(data: photo)
        } catch {
            guard attachments.contains(where: { $0.id == id }) else { return }
            Logger.chat.error("Couldn't prepare a chat photo: \(String(describing: error))")
            attachments.removeAll { $0.id == id }
            // Said once for the photos picked together: the first failure in its own words (offline, say), a
            // second one as several photos that couldn't be used.
            failure = failure == nil ? ChatFailure(error) : .unusablePhotos
        }
    }

    /// Removes one photo, ready or still preparing; the others keep their places.
    func removeAttachment(_ id: UUID) {
        attachments.removeAll { $0.id == id }
    }

    // MARK: What the stylist is told

    /// The closet in a stable order, so a piece keeps its number from one message to the next: by category as an
    /// outfit is layered, then by name.
    static func ordered(_ closet: [Item]) -> [Item] {
        closet.sorted {
            ($0.category.layerOrder, $0.name, $0.id) < ($1.category.layerOrder, $1.name, $1.id)
        }
    }

    /// The completed exchanges before `message`, oldest first, the last `historyLength`, as text. Photos are sent
    /// once: afterwards their message reads as the stylist's description of them.
    static func history(before message: ChatMessage, in messages: [ChatMessage]) -> [ChatExchange] {
        let earlier = messages.filter { $0.order < message.order }
        let pairs = earlier.indices.dropLast().compactMap { index -> (ChatMessage, ChatMessage)? in
            let (user, answer) = (earlier[index], earlier[index + 1])
            return user.author == .user && answer.author == .stylist ? (user, answer) : nil
        }
        // Only the exchanges sent are read out: an older message's photos are files on disk, read to be counted.
        return pairs.suffix(historyLength).map { user, answer in
            ChatExchange(user: said(by: user), stylist: said(by: answer))
        }
    }

    private static func said(by message: ChatMessage) -> String {
        switch message.author {
        case .user:
            let count = message.photos.count
            let text = message.text.isEmpty ? ChatExchange.photoOnlyText(photos: count) : message.text
            guard count > 0 else { return text }
            let label = count > 1 ? "\(count) photos" : "Photo"
            return text + "\n" + (message.photoDescription.map { "[\(label): \($0)]" } ?? "[\(label)]")
        case .stylist:
            let outfits = message.outfits.map { outfit in
                let occasion = outfit.occasionValue?.title ?? outfit.occasion
                return "Outfit (\(occasion)): \(outfit.names.joined(separator: ", ")). \(outfit.why)"
            }
            return ([message.text] + outfits).joined(separator: "\n")
        }
    }

    /// An outfit shown earlier, from the closet as it is now. Nil when a piece was deleted or isn't available, or
    /// when the outfit no longer holds together: a piece edited since (shoes retagged as an accessory) would be
    /// left out of it silently.
    static func outfit(_ stored: StoredChatOutfit, in closet: [Item]) -> Outfit? {
        let byID = Dictionary(closet.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let pieces = stored.itemIDs.compactMap { byID[$0] }
        guard !pieces.isEmpty, pieces.count == stored.itemIDs.count, pieces.allSatisfy(\.isAvailable),
              let outfit = Outfit(orderedIDs: stored.itemIDs, item: { byID[$0] }),
              outfit.allItems.count == pieces.count, Rules.compositionViolations(of: outfit).isEmpty,
              // The chat proposes one top for now (`ClaudeStylistChat.decode`).
              outfit.innerTop == nil
        else { return nil }
        return outfit
    }

    // MARK: Storage

    private var nextOrder: Int {
        (messages.last?.order ?? -1) + 1
    }

    private func reload() {
        do {
            messages = try context.fetch(FetchDescriptor<ChatMessage>(sortBy: [SortDescriptor(\.order)]))
        } catch {
            Logger.chat.error("Couldn't read the conversation: \(String(describing: error))")
            messages = []
        }
    }

    /// Saves, or puts back what was there and says so.
    private func save() -> Bool {
        do {
            try context.save()
            return true
        } catch {
            Logger.chat.error("Couldn't save the conversation: \(String(describing: error))")
            context.rollback()
            failure = .notSaved
            reload()
            return false
        }
    }
}

/// A photo for the next message: its place is kept from when it's picked, and it's filled once prepared.
struct ChatAttachment: Identifiable {
    let id: UUID
    /// The JPEG to send; nil while it's being prepared.
    var photo: Data?
    /// The photo decoded once, for the composer to show: decoding it on every keystroke is slow.
    var preview: UIImage?
}
