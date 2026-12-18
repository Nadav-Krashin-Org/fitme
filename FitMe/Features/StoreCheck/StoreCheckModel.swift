import FitEngine
import Foundation
import Observation
import os
import SwiftData

/// "Before you buy": a photo of a piece in a shop, read the way a closet photo is but kept in memory, then judged
/// against the closet. Nothing is stored unless the piece is bought.
@MainActor
@Observable
final class StoreCheckModel {
    /// Not Equatable, like `InsightsModel.State`: a result holds `Item`s, whose `==` is identity, so a result for an
    /// edited piece would compare equal to the last one and not be announced.
    enum Step {
        /// Waiting for a photo.
        case choosing
        /// Cutting the piece out and measuring its colors, on the iPhone.
        case preparing
        /// Claude is reading what the piece is.
        case reading
        /// The photo couldn't be read on the iPhone.
        case unreadablePhoto
        /// Claude couldn't say what the piece is; the details can be filled in by hand.
        case notRead(NotRead)
        case fillingIn
        case judging
        case judged(PurchaseCheck)
    }

    struct NotRead {
        let message: String
        /// The fix is in Settings: Claude is off, or there's no working API key.
        let opensSettings: Bool
        /// Asking again can help (the connection, a busy moment, an answer that couldn't be read).
        let canRetry: Bool
    }

    enum Purchase: Equatable {
        case notYet
        case added
        /// The same photo was added before; nothing more is added.
        case alreadyKept(KeptPlace)
        /// The closet couldn't be read or saved; the result stays, and Bought it can be tapped again.
        case failed
    }

    /// Where a photo already added is.
    enum KeptPlace: Equatable {
        /// In the closet, as the piece with this id.
        case closet(itemID: String)
        /// Waiting in the capture inbox to be reviewed.
        case inbox
    }

    /// Where a photo with this fingerprint already is, if anywhere. Throws when the store can't be read.
    typealias KeptLookup = @MainActor (_ fingerprint: String, _ context: ModelContext) throws -> KeptPlace?

    /// The photo as read on the iPhone (cropped to the piece once Claude has found it), and the hash of the bytes
    /// that came in: what's stored if the piece is bought.
    struct Photo {
        let processed: ProcessedPhoto
        let fingerprint: String
    }

    typealias Baselining = @Sendable ([Item], Wardrobe) async -> ClosetAnalyzer.Baseline
    typealias Considering = @Sendable (Item, ClosetAnalyzer.Baseline) async -> PurchaseCheck

    private(set) var step: Step = .choosing
    private(set) var photo: Photo?
    /// The piece as read or filled in, with any edits. Its id is temporary until it's bought.
    private(set) var piece: Item?
    /// Edited details are being judged; the last result stays up meanwhile.
    private(set) var isRejudging = false
    private(set) var purchase: Purchase = .notYet
    /// Set when a trip is on: the bag a bought piece can join.
    var tripBag: TripBag?
    /// Whose clothes the closet holds, as chosen on Your style; nil until it's chosen. The piece is judged by its
    /// dress codes.
    var wardrobe: Wardrobe?
    private(set) var bagAdd: BagAdd = .notYet

    private let processor: any PhotoProcessing
    private let tagger: any TaggingService
    private let context: ModelContext
    private let makeBaseline: Baselining
    private let consider: Considering
    private let save: (ModelContext) throws -> Void
    private let lookUpKept: KeptLookup
    /// How this build reaches Claude: only with the owner's own key is a rejected request fixed in Settings.
    private let access: ClaudeAccessKind
    /// The id the piece is judged under, new for each photo.
    private var pieceID = UUID().uuidString
    /// Counts what was asked: a photo, a reading or a judgment that finishes after a newer one was asked, or after
    /// Check another or Close, is dropped.
    private var request = 0
    private var readingInFlight: Task<TaggedReading, any Error>?
    /// What the closet can already do, worked out once while it and the wardrobe don't change: Check another
    /// reuses it.
    private var baseline: Baselined?

    private struct Baselined {
        let closet: [Item]
        let wardrobe: Wardrobe
        let work: Task<ClosetAnalyzer.Baseline, Never>
    }

    convenience init(
        processor: any PhotoProcessing,
        tagger: any TaggingService,
        analyzer: ClosetAnalyzer,
        context: ModelContext,
        access: ClaudeAccessKind
    ) {
        self.init(
            processor: processor,
            tagger: tagger,
            context: context,
            access: access,
            baseline: { await StoreCheckModel.baseline(for: $0, wardrobe: $1, with: analyzer) },
            consider: { await StoreCheckModel.consider($0, against: $1, with: analyzer) }
        )
    }

    init(
        processor: any PhotoProcessing,
        tagger: any TaggingService,
        context: ModelContext,
        access: ClaudeAccessKind,
        baseline: @escaping Baselining,
        consider: @escaping Considering,
        save: @escaping (ModelContext) throws -> Void = { try $0.save() },
        lookUpKept: @escaping KeptLookup = StoreCheckModel.whereKept
    ) {
        self.processor = processor
        self.tagger = tagger
        self.context = context
        makeBaseline = baseline
        self.consider = consider
        self.save = save
        self.lookUpKept = lookUpKept
        self.access = access
    }

    // MARK: Reading the photo

    /// Reads a photo and judges the piece in it. `load` hands over the photo's bytes (a library file, or a camera
    /// shot encoded); they're hashed as they come, as capture hashes them, so Bought it can tell a photo already
    /// added.
    func check(_ load: @escaping @MainActor () async throws -> Data, closet: [Item]) async {
        let current = beginAgain()
        step = .preparing
        // Worked out while the photo is read, which takes longer.
        _ = baselineWork(for: closet)
        let processed: ProcessedPhoto
        let fingerprint: String
        do {
            let image = try await load()
            guard current == request else { return }
            fingerprint = CaptureModel.fingerprint(of: image)
            processed = try await processor.process(image)
        } catch {
            guard current == request else { return }
            Logger.storeCheck.error("Couldn't read a store photo: \(Self.summary(of: error), privacy: .public)")
            step = .unreadablePhoto
            return
        }
        guard current == request else { return }
        photo = Photo(processed: processed, fingerprint: fingerprint)
        await read(current, closet: closet)
    }

    /// Asks Claude again about the same photo, after a failure that waiting can fix.
    func readAgain(closet: [Item]) async {
        guard case .notRead = step else { return }
        request += 1
        await read(request, closet: closet)
    }

    private func read(_ current: Int, closet: [Item]) async {
        guard let photo else { return }
        step = .reading
        let (tagger, processor) = (tagger, processor)
        let reading = Task { try await tagger.read(photo.processed, listing: nil, processor: processor) }
        readingInFlight = reading
        do {
            let read = try await reading.value
            guard current == request else { return }
            self.photo = Photo(processed: read.photo, fingerprint: photo.fingerprint)
            let colors = NamedTint.colors(read.photo.colors, name: read.tags.name)
            await judge(read.tags.item(id: pieceID, colors: colors), current: current, closet: closet)
        } catch {
            guard current == request else { return }
            step = .notRead(Self.notRead(error, access: access))
        }
    }

    // MARK: Filling in and editing

    /// Claude couldn't read it: fill in the details by hand, from the photo's own cutout and colors.
    func fillIn() {
        guard case .notRead = step else { return }
        request += 1
        step = .fillingIn
    }

    /// The piece to fill in: no details yet, the colors measured on the iPhone.
    var blankPiece: Item? {
        photo.map { ItemTags.blank.item(id: pieceID, colors: $0.processed.colors) }
    }

    func judgeFilledIn(_ item: Item, closet: [Item]) async {
        guard case .fillingIn = step else { return }
        request += 1
        var item = item
        item.colors = NamedTint.colors(item.colors, name: item.name)
        await judge(item, current: request, closet: closet)
    }

    /// Edited details are judged again; the same details change nothing. Once bought, the piece is edited from the
    /// closet instead.
    func edit(_ item: Item, closet: [Item]) async {
        guard case .judged = step, purchase != .added, let piece, !item.hasSameTags(as: piece) else { return }
        request += 1
        purchase = .notYet
        await judge(item, current: request, closet: closet)
    }

    private func judge(_ item: Item, current: Int, closet: [Item]) async {
        piece = item
        if case .judged = step {
            isRejudging = true
        } else {
            step = .judging
        }
        let baseline = await baselineWork(for: closet).value
        guard current == request else { return }
        let check = await consider(Self.withStandInName(item), baseline)
        guard current == request else { return }
        isRejudging = false
        step = .judged(check)
    }

    /// A piece filled in without a name is judged as its kind ("Top"), so its outfits read "Top with beige chinos",
    /// not " with beige chinos". The piece itself keeps its empty name: Bought it still asks for one.
    static func withStandInName(_ item: Item) -> Item {
        guard item.name.trimmingCharacters(in: .whitespaces).isEmpty else { return item }
        var named = item
        named.name = item.category.role
        return named
    }

    // MARK: Buying

    /// Adds the piece to the closet as it was read and edited, with its photo, cutout, colors and fingerprint, as
    /// confirming a capture does. A photo already in the closet or the inbox adds nothing. Not while edited details
    /// are being judged: the piece is already the edited one, and the verdict on screen is still the last one's.
    /// Opened from a trip, the piece joins its bag too. Gives back the piece's id in the closet: the one just
    /// added, or the one already there.
    @discardableResult
    func buy() -> String? {
        guard case .judged = step, !isRejudging, purchase != .added, let photo, let piece else { return nil }
        // A lookup that fails isn't "not there": adding then could make a second copy.
        let kept: KeptPlace?
        do {
            kept = try lookUpKept(photo.fingerprint, context)
        } catch {
            Logger.storeCheck.error("Couldn't look for a bought piece: \(Self.summary(of: error), privacy: .public)")
            purchase = .failed
            return nil
        }
        if let kept {
            purchase = .alreadyKept(kept)
        } else {
            let record = ItemRecord(item: piece, photo: photo.processed.photoJPEG, cutout: photo.processed.cutoutPNG)
            record.sourceFingerprint = photo.fingerprint
            context.insert(record)
            do {
                try save(context)
                purchase = .added
            } catch {
                Logger.storeCheck.error("Couldn't add a bought piece: \(Self.summary(of: error), privacy: .public)")
                context.delete(record)
                purchase = .failed
                return nil
            }
        }
        if tripBag?.joinsWithPurchase == true {
            addToBag()
        }
        return closetItemID
    }

    // MARK: Starting over

    /// Check another: back to the start. The closet's baseline is kept for as long as the closet doesn't change.
    func startOver() {
        _ = beginAgain()
        step = .choosing
    }

    /// The sheet was closed: whatever is on its way is dropped.
    func cancel() {
        request += 1
        readingInFlight?.cancel()
    }

    private func beginAgain() -> Int {
        request += 1
        readingInFlight?.cancel()
        readingInFlight = nil
        pieceID = UUID().uuidString
        photo = nil
        piece = nil
        isRejudging = false
        purchase = .notYet
        bagAdd = .notYet
        return request
    }

    private func baselineWork(for closet: [Item]) -> Task<ClosetAnalyzer.Baseline, Never> {
        let wardrobe = Wardrobe(chosen: wardrobe)
        if let baseline, closet.hasSameDetails(as: baseline.closet), wardrobe == baseline.wardrobe {
            return baseline.work
        }
        let makeBaseline = makeBaseline
        let work = Task { await makeBaseline(closet, wardrobe) }
        baseline = Baselined(closet: closet, wardrobe: wardrobe, work: work)
        return work
    }

    /// Off the main actor: it searches every piece in every kind of day, about half a second for the demo closet.
    @concurrent
    private nonisolated static func baseline(
        for closet: [Item],
        wardrobe: Wardrobe,
        with analyzer: ClosetAnalyzer
    ) async -> ClosetAnalyzer.Baseline {
        analyzer.baseline(for: closet, wardrobe: wardrobe)
    }

    @concurrent
    private nonisolated static func consider(
        _ piece: Item,
        against baseline: ClosetAnalyzer.Baseline,
        with analyzer: ClosetAnalyzer
    ) async -> PurchaseCheck {
        analyzer.consider(piece, baseline: baseline)
    }

    /// The closet first: a photo there and in the inbox is in the closet.
    static func whereKept(_ fingerprint: String, in context: ModelContext) throws -> KeptPlace? {
        var records = FetchDescriptor<ItemRecord>(predicate: #Predicate { $0.sourceFingerprint == fingerprint })
        records.fetchLimit = 1
        if let record = try context.fetch(records).first {
            return .closet(itemID: record.itemID)
        }
        let drafts = FetchDescriptor<CaptureDraft>(predicate: #Predicate { $0.fingerprint == fingerprint })
        return try context.fetchCount(drafts) > 0 ? .inbox : nil
    }

    /// An error's domain and code: what a log can show without holding what an answer or a file said.
    static func summary(of error: any Error) -> String {
        let error = error as NSError
        return "\(error.domain) \(error.code)"
    }
}

// MARK: A trip's bag

extension StoreCheckModel {
    /// The bag of the trip on now, which a bought piece can join.
    struct TripBag {
        /// "your bag" from the trip itself; "your Lisbon bag" from the Closet.
        let name: String
        /// Opened from the trip: Bought it puts the piece in the bag too. From the Closet, a button offers it.
        let joinsWithPurchase: Bool
        /// Adds the piece with this closet id to the bag; false when the trip couldn't be saved.
        let add: @MainActor (_ itemID: String) -> Bool
    }

    enum BagAdd: Equatable {
        case notYet
        case added
        /// The trip couldn't be saved; the piece is in the closet, and adding it to the bag can be tried again.
        case failed
    }

    /// The bought piece's id in the closet: just added, or already there. Nil for a photo still in the inbox.
    var closetItemID: String? {
        switch purchase {
        case .added: piece?.id
        case let .alreadyKept(.closet(itemID)): itemID
        case .alreadyKept(.inbox), .failed, .notYet: nil
        }
    }

    /// Puts the bought piece in the trip's bag. Only a piece in the closet: one in the inbox isn't a closet piece
    /// yet. When the trip can't be saved, the piece stays in the closet and this can be tried again.
    func addToBag() {
        guard let tripBag, bagAdd != .added, let itemID = closetItemID else { return }
        bagAdd = tripBag.add(itemID) ? .added : .failed
    }
}
