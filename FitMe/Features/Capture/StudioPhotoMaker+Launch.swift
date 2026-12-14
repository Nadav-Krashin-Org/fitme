import Foundation
import os
import SwiftData

// MARK: - Drafts, closet pieces, and drawings the last run lost

extension StudioPhotoMaker {
    func job(for draft: CaptureDraft) -> Job? {
        job(
            for: draft,
            id: draft.draftID,
            category: draft.tags?.category,
            name: draft.tags?.name,
            colors: draft.proposedItem.colors
        )
    }

    /// With the measured colors, not the owner's pick: the drawing is of the photographed piece, and its background
    /// is chosen from what the photo shows.
    func job(for record: ItemRecord) -> Job? {
        job(for: record, id: record.itemID, category: record.category, name: record.name, colors: record.photoColors)
    }

    /// The studio photos the last run lost (the app was closed while they were on their way), asked for again.
    /// - A piece with an attempt is asked for that attempt, at every launch, marked or not: the proxy draws an attempt
    ///   at most once, so asking again can't cost twice.
    /// - One without (left by a build before attempts) gets one new try, marked as the replacement, both saved here
    ///   with the rest; a marked one fails, to be tried by hand.
    /// - A draft still processing fails and gets its own try when it's processed again; a piece that can't be sent
    ///   (nothing to draw from, no permission, a build without studio photos) fails.
    func lostJobs(drafts: [CaptureDraft]) -> [Job] {
        let records = (try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []
        // Filtered in Swift: a #Predicate on the Codable `studioState` enum silently matches nothing in SwiftData.
        let lostDrafts = drafts.filter { $0.studioState == .pending }
        let lostRecords = records.filter { $0.studioState == .pending }
        guard !lostDrafts.isEmpty || !lostRecords.isEmpty else { return [] }
        let jobs = lostDrafts.compactMap { draft in
            draft.status == .processing ? resend(draft, isAllowed: false, job: job(for:))
                : lost(draft, id: draft.draftID, job: job(for:))
        } + lostRecords.compactMap { record in
            lost(record, id: record.itemID, job: job(for:))
        }
        do {
            try context.save()
        } catch {
            // Each try is saved again right before it's sent (`savedBeforeSending`).
            Logger.studio.error("Couldn't save the studio photos the last run lost: \(String(describing: error))")
        }
        return jobs
    }

    /// The job for the attempt the piece already has, left as it is. One that can't be asked for now (studio photos
    /// turned off, a build without them) fails keeping its attempt: a tap once they're back asks for it, and gets
    /// the drawing the proxy may have made. A piece with no attempt this build can read gets one new try.
    private func lost<Piece: StudioPhotoHolding>(_ piece: Piece, id: String, job makeJob: (Piece) -> Job?) -> Job? {
        guard let attempt = piece.attempt else { return resend(piece, isAllowed: true, job: makeJob) }
        guard let job = job(for: piece, id: id, attempt: attempt) else {
            piece.failStudio(.interrupted, keepingAttempt: true)
            return nil
        }
        return job
    }

    /// A new try for a lost drawing that had no attempt, marked as the one replacement, or nil with the piece failed.
    private func resend<Piece: StudioPhotoHolding>(
        _ piece: Piece,
        isAllowed: Bool,
        job makeJob: (Piece) -> Job?
    ) -> Job? {
        let mayResend = isAllowed && piece.studioResent != true
        // Failed first: a job is made only for a piece that isn't pending, and one that can't be made leaves it so.
        piece.failStudio(.interrupted)
        guard mayResend, let job = makeJob(piece) else { return nil }
        piece.studioResent = true
        return job
    }
}
