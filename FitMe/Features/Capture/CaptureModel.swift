import CryptoKit
import DeviceCheck
import FitEngine
import Foundation
import Observation
import os
import SwiftData

enum ProductImportError: Error, Equatable {
    case downloadFailed
    case unreadablePhoto

    var userMessage: String {
        switch self {
        case .downloadFailed: "Couldn't download that photo. Try another one."
        case .unreadablePhoto: "That photo couldn't be read. Try another one."
        }
    }
}

/// What applying a product photo to a closet item changed, so it can be undone.
struct ProductPhotoChange<Snapshot> {
    let previous: Snapshot
    /// Set when the photo was applied but Claude couldn't re-tag it.
    let taggingMessage: String?
}

/// Turns imported photos into reviewed closet items: photo → draft → processed and tagged → confirmed, with a
/// studio photo drawn after tagging when the owner allows it (`StudioPhotoMaker`).
///
/// Lives for the whole app session so processing continues while the user browses elsewhere.
@MainActor
@Observable
final class CaptureModel {
    /// Photos processed at once: enough to hide network latency, few enough to stay within memory and rate limits.
    private static let concurrency = 3

    private(set) var inFlight = 0
    /// Set by the launch's `resumePending()`, before it waits on anything.
    private var hasResumed = false
    /// Photos picked but not loaded yet: shown so the inbox never looks empty right after adding.
    private(set) var importing = 0
    /// What the last import skipped, if anything (duplicates, unreadable photos).
    private(set) var lastImportNote: String?

    let processor: any PhotoProcessing
    private let tagger: any TaggingService
    private let studio: StudioPhotoMaker
    private let transport: any HTTPTransport
    let context: ModelContext

    /// - Parameters:
    ///   - studio: Nil when this build can't make studio photos.
    ///   - activity: Background time for studio photos in flight.
    ///   - saveStudio: How the studio photo maker saves; tests pass one that fails.
    ///   - pause: How the maker waits before asking again for a drawing still being made; tests don't wait.
    init(
        processor: any PhotoProcessing,
        tagger: any TaggingService,
        studio: (any StudioRendering)?,
        studioConsent: any AIConsentStoring,
        activity: any AppActivity,
        transport: any HTTPTransport,
        context: ModelContext,
        saveStudio: @escaping (ModelContext) throws -> Void = { try $0.save() },
        pause: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.processor = processor
        self.tagger = tagger
        self.studio = StudioPhotoMaker(
            renderer: studio,
            consent: studioConsent,
            processor: processor,
            activity: activity,
            context: context,
            saveStudio: saveStudio,
            pause: pause
        )
        self.transport = transport
        self.context = context
    }

    /// Each loader fetches one photo (e.g. from the photo library). A draft is saved as soon as its photo loads,
    /// so nothing is lost if the app quits; photos already in the inbox or closet are skipped.
    func importPhotos(_ loaders: [@Sendable () async -> Data?]) async {
        importing += loaders.count
        lastImportNote = nil
        var known = knownFingerprints()
        var drafts: [CaptureDraft] = []
        var duplicates = 0
        var unreadable = 0

        for load in loaders {
            let image = await load()
            importing -= 1
            guard let image else {
                unreadable += 1
                continue
            }
            let fingerprint = Self.fingerprint(of: image)
            guard known.insert(fingerprint).inserted else {
                duplicates += 1
                continue
            }
            let draft = CaptureDraft(originalImage: image, fingerprint: fingerprint)
            context.insert(draft)
            save()
            drafts.append(draft)
        }

        lastImportNote = Self.note(duplicates: duplicates, unreadable: unreadable)
        await process(drafts)
    }

    /// At launch: picks up drafts left mid-processing by the last run, sends again the studio photos it lost, and
    /// gives pieces whose studio photo was kept before its colors counted those colors.
    /// Runs once per launch, however often it's called (SwiftUI starts a view's task again when it reappears).
    func resumePending() async {
        guard !hasResumed else { return }
        hasResumed = true
        // Filtered in Swift: a #Predicate on the Codable `status` enum silently matches nothing in SwiftData.
        // There are only ever a handful of drafts.
        let drafts = (try? context.fetch(FetchDescriptor<CaptureDraft>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let lost = studio.lostJobs(drafts: drafts)
        async let resent: Void = studio.draw(lost)
        async let repaired: Void = repairColorsFromStudioPhotos()
        await process(drafts.filter { $0.status == .processing })
        await resent
        await repaired
    }

    func retry(_ draft: CaptureDraft) async {
        draft.status = .processing
        draft.errorMessage = nil
        save()
        await process([draft])
    }

    /// Adds the reviewed item to the closet and removes the draft.
    /// A studio photo still being drawn lands on the closet piece when it arrives.
    func confirm(_ draft: CaptureDraft, as item: Item) {
        let record = ItemRecord(item: item, photo: draft.photo)
        // The draft's colors, not the review screen's copy of them: a studio photo may have landed since the copy was
        // made, and replaced them. No editor changes colors, but the name the piece is saved under may say olive where
        // tagging didn't.
        record.colors = NamedTint.colors(draft.colors.map(\.itemColor), name: item.name).map(StoredColor.init)
        record.takeStudio(from: draft.studioPhotos)
        record.sourceFingerprint = draft.fingerprint
        record.brand = draft.brand
        record.productURL = draft.productURL
        context.insert(record)
        context.delete(draft)
        save()
    }

    func discard(_ draft: CaptureDraft) {
        context.delete(draft)
        save()
    }

    /// Replaces the draft's photo with one from its product page and re-tags it with what the shop states.
    /// The owner's original photo is kept. If only the tagging fails, the new photo stays with the old tags.
    /// - Returns: What the draft was before, for Undo, and why it wasn't re-tagged, if it wasn't.
    @discardableResult
    func useProductPhoto(at imageURL: URL, from page: ProductPage, for draft: CaptureDraft) async throws
        -> ProductPhotoChange<CaptureDraft.Snapshot> {
        let (photo, outcome) = try await productPhoto(at: imageURL, from: page, id: draft.draftID)
        let previous = draft.snapshot
        draft.photo = photo.photoJPEG
        // A shop's photo is already a clean product shot: it isn't redrawn.
        draft.startStudio(phoneCutout: photo.cutoutPNG, source: nil)
        let tags = outcome.tags ?? draft.tags
        draft.colors = NamedTint.colors(photo.colors, name: tags?.name ?? page.name).map(StoredColor.init)
        draft.status = tags == nil ? .failed : .ready
        draft.tags = tags ?? Self.untagged(named: page.name)
        draft.errorMessage = outcome.errorMessage
        draft.brand = page.brand
        draft.productURL = page.url
        save()
        return ProductPhotoChange(previous: previous, taggingMessage: outcome.errorMessage)
    }

    func restore(_ draft: CaptureDraft, to snapshot: CaptureDraft.Snapshot) {
        draft.restore(snapshot)
        studio.settleRestored(draft, id: draft.draftID)
        save()
    }

    /// Gives a closet item the shop's photo and tags. Wear history and availability stay as they are.
    /// If only the tagging fails, the item keeps its tags and takes the new photo and colors. Either way the owner's
    /// colors are cleared: he chose this photo, and its colors come with it.
    /// - Returns: What the item was before, for Undo, and why it wasn't re-tagged, if it wasn't.
    func useProductPhoto(at imageURL: URL, from page: ProductPage, for record: ItemRecord) async throws
        -> ProductPhotoChange<ItemRecord.Snapshot> {
        let (photo, outcome) = try await productPhoto(at: imageURL, from: page, id: record.itemID)
        let previous = record.snapshot
        var item = outcome.tags?.item(id: record.itemID, colors: photo.colors) ?? record.item
        item.colors = NamedTint.colors(photo.colors, name: item.name)
        item.isAvailable = record.isAvailable
        record.update(from: item)
        record.ownerColors = nil
        record.photo = photo.photoJPEG
        record.startStudio(phoneCutout: photo.cutoutPNG, source: nil)
        record.brand = page.brand
        record.productURL = page.url
        save()
        return ProductPhotoChange(previous: previous, taggingMessage: outcome.errorMessage)
    }

    func restore(_ record: ItemRecord, to snapshot: ItemRecord.Snapshot) {
        record.restore(snapshot)
        studio.settleRestored(record, id: record.itemID)
        save()
    }

    /// Downloads, cuts out and tags one product photo. Throws when there is no usable photo; a tagging failure
    /// is reported in the outcome instead, because the photo alone is still worth having.
    private func productPhoto(at imageURL: URL, from page: ProductPage, id: String) async throws
        -> (ProcessedPhoto, Outcome) {
        inFlight += 1
        defer { inFlight -= 1 }
        let image = try await download(imageURL)
        let outcome = await Self.run(
            Job(id: id, image: image, listing: page.listingText),
            processor: processor,
            tagger: tagger
        )
        guard let photo = outcome.photo else { throw ProductImportError.unreadablePhoto }
        return (photo, outcome)
    }

    /// With no tags at all, the shop's name for the product still beats an empty field.
    private static func untagged(named name: String) -> ItemTags {
        var tags = ItemTags.blank
        tags.name = name
        return tags
    }

    private func download(_ url: URL) async throws -> Data {
        guard let (data, response) = try? await transport.send(URLRequest(url: url)),
              let http = response as? HTTPURLResponse, (200 ..< 300).contains(http.statusCode), !data.isEmpty
        else { throw ProductImportError.downloadFailed }
        return data
    }

    // MARK: Processing

    private struct Job: Sendable {
        let id: String
        let image: Data
        /// The shop's description, when the image came from a product page.
        var listing: String?
    }

    private struct Outcome: Sendable {
        let id: String
        let photo: ProcessedPhoto?
        let tags: ItemTags?
        let errorMessage: String?
        /// Tagging's reading of the neckline, kept with the studio source.
        var neckline: Neckline?
    }

    private enum Finished: Sendable {
        case tagged(Outcome)
        case drawn
    }

    /// Tags a few photos at a time, and starts each one's studio photo as soon as it's tagged; those wait for one of
    /// the studio's shared slots (`StudioPhotoMaker.draw`).
    private func process(_ drafts: [CaptureDraft]) async {
        let jobs = drafts.map { Job(id: $0.draftID, image: $0.originalImage) }
        guard !jobs.isEmpty else { return }
        inFlight += jobs.count

        let processor = processor
        let tagger = tagger
        await withTaskGroup(of: Finished.self) { group in
            var toTag = jobs[...]
            var tagging = 0
            while true {
                while tagging < Self.concurrency, let job = toTag.popFirst() {
                    group.addTask { await .tagged(Self.run(job, processor: processor, tagger: tagger)) }
                    tagging += 1
                }
                guard let finished = await group.next() else { break }
                switch finished {
                case let .tagged(outcome):
                    tagging -= 1
                    inFlight -= 1
                    if let job = apply(outcome) {
                        let studio = studio
                        group.addTask {
                            await studio.draw(job)
                            return .drawn
                        }
                    }
                case .drawn:
                    break
                }
            }
        }
    }

    private nonisolated static func run(
        _ job: Job,
        processor: any PhotoProcessing,
        tagger: any TaggingService
    ) async -> Outcome {
        let photo: ProcessedPhoto
        do {
            photo = try await processor.process(job.image)
        } catch {
            return Outcome(id: job.id, photo: nil, tags: nil, errorMessage: "Couldn't read this photo.")
        }
        do {
            let read = try await tagger.read(photo, listing: job.listing, processor: processor)
            return Outcome(id: job.id, photo: read.photo, tags: read.tags, errorMessage: nil, neckline: read.neckline)
        } catch {
            return Outcome(id: job.id, photo: photo, tags: nil, errorMessage: message(for: error))
        }
    }

    /// - Returns: The draft's studio photo to draw, if it gets one.
    private func apply(_ outcome: Outcome) -> StudioPhotoMaker.Job? {
        let id = outcome.id
        guard let draft = try? context.fetch(FetchDescriptor<CaptureDraft>(predicate: #Predicate { $0.draftID == id }))
            .first
        else { return nil } // discarded while processing
        if let photo = outcome.photo {
            draft.photo = photo.photoJPEG
            draft.startStudio(
                phoneCutout: photo.cutoutPNG,
                source: photo.studioSource,
                sourceIsCrop: photo.studioSourceIsCrop,
                neckline: outcome.neckline,
                isTooClose: photo.isTooClose
            )
            draft.colors = NamedTint.colors(photo.colors, name: outcome.tags?.name ?? "").map(StoredColor.init)
        }
        draft.tags = outcome.tags
        draft.errorMessage = outcome.errorMessage
        draft.status = outcome.errorMessage == nil ? .ready : .failed
        // A close-up is never sent on its own: only when the owner, having seen it, taps Make a studio photo.
        let job = draft.studioState == .tooClose ? nil : studio.job(for: draft)
        save()
        return job
    }

    nonisolated static let offlineMessage = "Couldn't reach Claude. Check your connection, then tap Retry."

    /// What the inbox row says. Failures outside Claude carry their code (and are logged), so a tester's screenshot
    /// is enough to trace them.
    nonisolated static func message(for error: Error) -> String {
        if !(error is ClaudeError) {
            Logger.capture.error("Tagging failed: \(String(describing: error), privacy: .public)")
        }
        switch error {
        case let error as ClaudeError:
            return error.userMessage
        case TaggingError.invalidTags:
            return "FitMe couldn't fill in the details. Add them yourself or try again."
        case is URLError:
            return offlineMessage
        case let error as DCError:
            return "Apple couldn't verify this iPhone just now (code \(error.errorCode)). Try again in a minute."
        default:
            let error = error as NSError
            return "Tagging failed (\(error.domain) \(error.code)). Try again or tag it by hand."
        }
    }

    // MARK: Duplicates

    static func fingerprint(of image: Data) -> String {
        SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
    }

    private func knownFingerprints() -> Set<String> {
        let drafts = (try? context.fetch(FetchDescriptor<CaptureDraft>())) ?? []
        let records = (try? context.fetch(FetchDescriptor<ItemRecord>())) ?? []
        return Set(drafts.compactMap(\.fingerprint) + records.compactMap(\.sourceFingerprint))
    }

    static func note(duplicates: Int, unreadable: Int) -> String? {
        let parts = [
            duplicates > 0 ? "Skipped \(duplicates) photo\(duplicates == 1 ? "" : "s") already added." : nil,
            unreadable > 0 ? "Couldn't load \(unreadable) photo\(unreadable == 1 ? "" : "s")." : nil,
        ].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private func save() {
        do {
            try context.save()
        } catch {
            Logger.capture.error("Couldn't save capture drafts: \(String(describing: error))")
        }
    }
}

// MARK: - Studio photos

extension CaptureModel {
    var canMakeStudioPhotos: Bool {
        studio.isAvailable
    }

    /// Tries again, or for the first time, once the owner allows it, or asks for a close-up's.
    func makeStudioPhoto(for draft: CaptureDraft) async {
        guard let job = studio.job(for: draft) else { return }
        save()
        await studio.draw([job])
    }

    func makeStudioPhoto(for record: ItemRecord) async {
        guard let job = studio.job(for: record) else { return }
        save()
        await studio.draw([job])
    }

    /// The photos in the inbox that weren't sent while the studio question was open: sent once it's answered yes.
    func makeWaitingStudioPhotos() async {
        let drafts = (try? context.fetch(FetchDescriptor<CaptureDraft>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        let jobs = drafts.filter { $0.status != .processing && $0.studioState == nil }.compactMap(studio.job(for:))
        guard !jobs.isEmpty else { return }
        save()
        await studio.draw(jobs)
    }

    /// Switches a piece between its studio photo and the phone's.
    func showStudio(_ shows: Bool, for holder: some StudioPhotoHolding) {
        holder.showStudio(shows)
        save()
    }
}
