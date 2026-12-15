import FitEngine
import Foundation
import os
import SwiftData

/// Persists reactions to suggested outfits: learned taste, saved outfits, and what was worn when.
@MainActor
struct FeedbackRecorder {
    let context: ModelContext

    /// The stored profile, or an empty one before any feedback.
    func profile() -> StyleProfile {
        storedRecord()?.profile ?? StyleProfile()
    }

    /// Likes and dislikes. Wearing goes through `wear`, which also keeps the wear history.
    func record(_ feedback: OutfitFeedback, for outfit: Outfit, on date: Date = .now) {
        updateProfile { $0.record(feedback, for: outfit, on: date) }
        save()
    }

    /// Logs an outfit as worn: it teaches the engine, rests its pieces for a few days, and lands in the history.
    @discardableResult
    func wear(_ outfit: Outfit, occasion: Occasion?, on date: Date = .now) -> WearEntry {
        updateProfile { $0.record(.wore, for: outfit, on: date) }
        let pieces = records(Set(outfit.allItems.map(\.id)))
        let entry = WearEntry(
            outfit: outfit,
            occasion: occasion,
            wornOn: date,
            previousLastWorn: Dictionary(uniqueKeysWithValues: pieces.compactMap { record in
                record.lastWorn.map { (record.itemID, $0) }
            })
        )
        for piece in pieces {
            piece.wearCount += 1
            piece.lastWorn = date
        }
        context.insert(entry)
        save()
        return entry
    }

    /// Takes back a wear: the history entry, the learned pairing, and each piece's wear count and date.
    func unwear(_ entry: WearEntry) {
        let pieces = records(Set(entry.itemIDs))
        // As it was worn: in the entry's order, which says which of two tops was over the other.
        let itemsByID = Dictionary(pieces.map { ($0.itemID, $0.item) }) { first, _ in first }
        if let worn = Outfit(orderedIDs: entry.itemIDs, item: { itemsByID[$0] }) {
            updateProfile { $0.revert(.wore, for: worn, recordedOn: entry.wornOn, loggedOn: entry.loggedAt) }
        }
        let previous = entry.previousLastWorn
        for piece in pieces {
            piece.wearCount = max(0, piece.wearCount - 1)
            // Only roll the date back if nothing was worn since.
            if piece.lastWorn == entry.wornOn {
                piece.lastWorn = previous[piece.itemID]
            }
        }
        context.delete(entry)
        save()
    }

    /// Keeps a photo of the person in the outfit with the wear, replaces it, or (nil) removes it. If it can't be
    /// stored (a full iPhone), the wear is left as it was and the error is thrown, so the screen can say so and
    /// doesn't show a photo that won't be there next time.
    func setPhoto(_ photo: Data?, for entry: WearEntry, at date: Date = .now) throws {
        let previous = (photo: entry.photo, addedAt: entry.photoAddedAt)
        entry.photo = photo
        entry.photoAddedAt = photo == nil ? nil : date
        do {
            try context.save()
        } catch {
            entry.photo = previous.photo
            entry.photoAddedAt = previous.addedAt
            throw error
        }
    }

    /// "Undo" on the toast that logged a wear: takes the wear back, unless a photo was kept with it since. A wear
    /// with a photo is taken back from its card, which asks first, since the photo goes with it.
    func undoWear(_ entry: WearEntry) {
        guard !entry.hasPhoto else { return }
        unwear(entry)
    }

    /// The entry logging this outfit on the same day as `date`, if any.
    func wearEntry(for outfitID: String, on date: Date = .now, calendar: Calendar = .current) -> WearEntry? {
        let entries = (try? context
            .fetch(FetchDescriptor<WearEntry>(predicate: #Predicate { $0.outfitID == outfitID })))
        return entries?.first { calendar.isDate($0.wornOn, inSameDayAs: date) }
    }

    /// Takes back a like or dislike recorded on `recordedOn` (wear history is left alone).
    func revert(_ feedback: OutfitFeedback, for outfit: Outfit, recordedOn: Date) {
        updateProfile { $0.revert(feedback, for: outfit, recordedOn: recordedOn) }
        save()
    }

    /// ♥: saves the outfit and learns that you like it. `occasion` is nil for one that stood in for another.
    func like(_ outfit: Outfit, occasion: Occasion?, on date: Date = .now) {
        saveOutfit(outfit, occasion: occasion, on: date)
        record(.liked, for: outfit, on: date)
    }

    /// Takes a ♥ back: removes the saved outfit and what's left of the like, which has faded since it was saved.
    /// `savedID` is the saved entry's ID when it can differ from `outfit.id` (a piece of it was deleted since).
    func unlike(_ outfit: Outfit, savedID: String? = nil) {
        let id = savedID ?? outfit.id
        let likedOn = savedOutfit(id: id)?.savedAt ?? .now
        removeSavedOutfit(id: id)
        revert(.liked, for: outfit, recordedOn: likedOn)
    }

    /// Forgets everything learned from reactions, hidden outfits included. Saved outfits, wear history and what the
    /// user set themselves (temperature, stated taste) stay.
    func resetLearning() {
        updateProfile { $0.forgetLearned(asOf: .now) }
        save()
    }

    /// How the user feels the temperature (Settings).
    func setTemperatureFeel(_ feel: TemperatureFeel) {
        updateProfile { $0.temperatureFeel = feel }
        save()
    }

    /// The taste the user stated on Your style.
    func setPreferences(_ preferences: StylePreferences) {
        updateProfile { $0.preferences = preferences }
        save()
    }

    /// Removes one learned color pairing (Your style).
    func forget(_ pairing: ColorPairing, on date: Date = .now) {
        updateProfile { $0.forget(pairing, asOf: date) }
        save()
    }

    /// Makes an outfit hidden with ✕ eligible again (Your style), by the id it was hidden under.
    func bringBack(hiddenAs id: String, on date: Date = .now) {
        updateProfile { $0.bringBack(hiddenAs: id, asOf: date) }
        save()
    }

    func saveOutfit(_ outfit: Outfit, occasion: Occasion?, on date: Date = .now) {
        guard savedOutfit(id: outfit.id) == nil else { return }
        context.insert(SavedOutfit(outfit: outfit, occasion: occasion, savedAt: date))
        save()
    }

    func removeSavedOutfit(id: String) {
        guard let saved = savedOutfit(id: id) else { return }
        context.delete(saved)
        save()
    }

    private func records(_ ids: Set<String>) -> [ItemRecord] {
        ((try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []).filter { ids.contains($0.itemID) }
    }

    private func savedOutfit(id: String) -> SavedOutfit? {
        try? context.fetch(FetchDescriptor<SavedOutfit>(predicate: #Predicate { $0.outfitID == id })).first
    }

    private func updateProfile(_ change: (inout StyleProfile) -> Void) {
        let record = storedRecord() ?? {
            let new = StyleProfileRecord()
            context.insert(new)
            return new
        }()
        var profile = record.profile
        change(&profile)
        record.profile = profile
    }

    private func storedRecord() -> StyleProfileRecord? {
        try? context.fetch(FetchDescriptor<StyleProfileRecord>()).first
    }

    private func save() {
        do {
            try context.save()
        } catch {
            Logger.today.error("Couldn't save feedback: \(String(describing: error))")
        }
    }
}
