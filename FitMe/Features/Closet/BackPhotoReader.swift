import FitEngine
import Foundation
import Observation
import os
import SwiftData

/// Reads the look of a piece's back from its back photo and keeps it on the piece (`ItemRecord.backReading`), so
/// outfits count a print across the shoulders. One for the whole app: a piece can be open on two item screens, and
/// its photo is read once.
///
/// A photo is read when it's added or replaced (`BackPhotoEditor`), or when the owner asks on the item screen.
/// Never again on its own: a reading that can't be made (AI turned off, no connection, the month's allowance
/// used, a photo that may show more than the piece) leaves the photo "not read yet", with the reason, until he
/// asks. Only of a piece whose back outfits count (`ItemCategory.isSeenFromBehind`): a bag's back photo is shown,
/// and reading it would send a photo and use the allowance for nothing.
@MainActor
@Observable
final class BackPhotoReader {
    /// One photo of one piece.
    private struct Reading: Hashable {
        let itemID: String
        let revision: String?
    }

    private let processor: any PhotoProcessing
    private let tagger: any BackTagging
    /// The readings being made, so a photo is read once however often it's asked for.
    private var underway: [Reading: Task<Void, Never>] = [:]
    /// Why each piece's latest reading wasn't made or kept, by item id, in words for the item screen.
    private var problems: [String: String] = [:]
    private let access: ClaudeAccessKind
    private let save: @MainActor (ModelContext) throws -> Void

    /// `access` words a rejected key (`StoreCheckModel.message`). `save` is the context's own; a test gives one
    /// that fails.
    nonisolated init(
        processor: any PhotoProcessing,
        tagger: any BackTagging,
        access: ClaudeAccessKind,
        save: @escaping @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) {
        self.processor = processor
        self.tagger = tagger
        self.access = access
        self.save = save
    }

    func isReading(_ record: ItemRecord) -> Bool {
        underway[Reading(itemID: record.itemID, revision: record.backPhotoRevision)] != nil
    }

    /// Why the piece's back photo is still not read, when a reading was tried.
    func problem(for record: ItemRecord) -> String? {
        problems[record.itemID]
    }

    /// The piece was given another back photo, or none. What went wrong with the old one no longer applies, and a
    /// reading of it still under way is cancelled: its request may be waiting to be authorized (App Attest signs
    /// it, which can take a while) after the reader's last look at the piece, and a cancelled request is never
    /// posted (`SignedRequest.post`).
    func backPhotoChanged(for itemID: String) {
        problems[itemID] = nil
        for (reading, task) in underway where reading.itemID == itemID {
            task.cancel()
        }
    }

    /// Reads the piece's back photo and keeps what it shows. A photo already being read isn't read again (the piece
    /// open on two screens, "Read the back" tapped twice): the reading under way is returned. Nil when there's
    /// nothing to read: no back photo, or a piece whose back outfits don't count.
    @discardableResult
    func read(_ record: ItemRecord) -> Task<Void, Never>? {
        guard record.category.isSeenFromBehind, let photo = record.backPhoto else { return nil }
        let itemID = record.itemID
        let reading = Reading(itemID: itemID, revision: record.backPhotoRevision)
        if let task = underway[reading] {
            return task
        }
        problems[itemID] = nil
        let name = record.name
        let category = record.category
        let task = Task {
            defer { underway[reading] = nil }
            do {
                // In memory, and only the piece alone on white comes back: nothing of the photo is sent when it
                // may show the wearer or what the piece lies on (`ImagePipeline.pieceAloneOnWhite`).
                let alone = try await processor.pieceAloneOnWhite(in: photo)
                // Picking the piece out takes a moment. A photo removed or replaced meanwhile is one the owner
                // took back, and a piece refiled as an extra has no back to read: it isn't sent.
                guard isStill(reading, theBackOf: record) else { return }
                let look = try await tagger.readBack(jpeg: alone, name: name, category: category)
                try keep(look, on: record, readFrom: reading)
            } catch {
                // Cancelled because the photo was taken back: not a failure to tell the owner about.
                guard !Task.isCancelled else { return }
                Logger.capture.error("Couldn't read a back photo: \(String(describing: error))")
                if isStill(reading, theBackOf: record) {
                    problems[itemID] = Self.message(for: error, access: access)
                }
            }
        }
        underway[reading] = task
        return task
    }

    /// Kept only on the photo it was read from: the piece may have been deleted meanwhile, or its back photo removed
    /// or replaced, and a reading of the old photo says nothing about the new one.
    private func keep(_ look: BackLook, on record: ItemRecord, readFrom reading: Reading) throws {
        guard isStill(reading, theBackOf: record), let context = record.modelContext else { return }
        let previous = record.backReading
        record.backReading = look
        do {
            // At once, like the photo itself: a reading the item screen showed is there next time.
            try save(context)
        } catch {
            record.backReading = previous
            throw error
        }
    }

    private func isStill(_ reading: Reading, theBackOf record: ItemRecord) -> Bool {
        !record.isDeleted && record.modelContext != nil && record.backPhoto != nil
            && record.backPhotoRevision == reading.revision && record.category.isSeenFromBehind
    }

    /// The reason under "Back not read yet". Only what is the back photo's own is worded here; why Claude couldn't
    /// answer is said as it is of a photo taken in a shop (`StoreCheckModel.message`), whose way out is this
    /// screen's too: filling in the details yourself.
    static func message(for error: any Error, access: ClaudeAccessKind) -> String {
        switch error {
        case BackPhotoRefusal.noCutout:
            "FitMe couldn't pick the piece out of this photo. Try one on a plain background, or set it yourself."
        case BackPhotoRefusal.personOrSurface:
            "This photo shows a person or what the piece lies on, so it isn't sent. Use one of the piece alone, "
                + "laid flat or on a hanger, or set it yourself."
        case is ImagePipelineError:
            "FitMe couldn't open this photo. Try another one, or set it yourself."
        default:
            StoreCheckModel.message(for: error, access: access)
        }
    }
}
