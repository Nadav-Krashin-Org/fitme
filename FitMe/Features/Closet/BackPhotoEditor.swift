import Foundation
import Observation
import os
import SwiftData

/// Adds, replaces and removes a closet piece's photo of its back, on the item screen. The photo is kept as taken
/// (upright and downscaled, as a wear photo is): nothing is cut out, tagged or measured from it, since the front is
/// what the piece is styled and colored by.
@MainActor
@Observable
final class BackPhotoEditor {
    /// Why a back photo wasn't kept or removed.
    enum Problem {
        case unusable, notStored

        var title: String {
            switch self {
            case .unusable: "Couldn't use that photo"
            case .notStored: "Couldn't save the change"
            }
        }

        var message: String {
            switch self {
            case .unusable: "Try another one."
            case .notStored: "Your iPhone may be out of space. The back photo is as it was."
            }
        }
    }

    var problem: Problem?
    /// Every item screen's changes, in the order asked: a photo still being prepared when something newer was asked
    /// for the same piece (a Remove, or another photo, on this screen or another) is dropped, so a slow library photo
    /// can't bring back one just removed.
    private let changes: BackPhotoChanges

    init(changes: BackPhotoChanges) {
        self.changes = changes
    }

    /// Prepares a new back photo and keeps it. The old one stays until the new one is ready, and stays if it fails.
    @discardableResult
    func replace(on record: ItemRecord, with prepare: @escaping () async throws -> Data) -> Task<Void, Never> {
        let itemID = record.itemID
        let change = changes.begin(for: itemID)
        return Task {
            do {
                let photo = try await prepare()
                guard changes.isLatest(change, for: itemID) else { return }
                store(photo, on: record)
            } catch {
                Logger.capture.error("Couldn't prepare a back photo: \(String(describing: error))")
                if changes.isLatest(change, for: itemID) {
                    problem = .unusable
                }
            }
        }
    }

    func remove(from record: ItemRecord) {
        _ = changes.begin(for: record.itemID)
        store(nil, on: record)
    }

    /// Saves at once: the item screen saves its other edits on leaving, but a photo the owner saw kept must be there
    /// next time, and one that can't be stored is put back and said so.
    private func store(_ photo: Data?, on record: ItemRecord) {
        // The piece may have been deleted while the photo was on its way.
        guard !record.isDeleted, let context = record.modelContext else { return }
        let previous = record.backPhoto
        record.backPhoto = photo
        do {
            try context.save()
        } catch {
            Logger.capture.error("Couldn't store a back photo: \(String(describing: error))")
            record.backPhoto = previous
            problem = .notStored
        }
    }
}

/// The order changes to pieces' back photos were asked in, across every item screen. A piece's screen can be left
/// while a library photo still loads and the piece opened again on a new screen (or open twice, through "Outfits with
/// this"): what's asked on the new one must win over the photo still on its way from the old.
final class BackPhotoChanges: Sendable {
    private struct State {
        var asked = 0
        /// The latest change asked for each piece, by item id.
        var latest: [String: Int] = [:]
    }

    private let state = OSAllocatedUnfairLock(initialState: State())

    /// Notes a new change to the piece's back photo; every earlier one for it is out of date from now on.
    func begin(for itemID: String) -> Int {
        state.withLock { state in
            state.asked += 1
            state.latest[itemID] = state.asked
            return state.asked
        }
    }

    /// Whether nothing newer was asked for the piece since `change`.
    func isLatest(_ change: Int, for itemID: String) -> Bool {
        state.withLock { $0.latest[itemID] == change }
    }
}
