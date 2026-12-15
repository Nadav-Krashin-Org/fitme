import FitEngine
import Foundation
import Observation
import os
import SwiftData

/// One packed trip: its day plan and packing list, edits to the bag, trip mode, the stylist's review and the debrief.
@MainActor
@Observable
final class TripModel {
    enum ReviewState: Equatable {
        case idle
        case loading
        case reviewed(CapsuleReview)
        case failed(String)
    }

    let record: TripRecord
    private(set) var details: TripDetails
    private(set) var review: ReviewState = .idle
    /// True while the days are being replanned after an edit to the bag.
    private(set) var isReplanning = false
    var toast: Toast?

    /// During the trip, what "New in your bag" offers for each piece waiting there.
    private(set) var offers: [String: Offer] = [:]

    enum Offer: Equatable {
        /// The soonest slot the piece suits, or the one "Another day" moved on to, and the outfit for it.
        case slot(SlotChoice)
        /// Nothing in the bag goes with it yet.
        case nothingFits
    }

    private let planner: TripPlanner
    private let reviewer: any CapsuleReviewing
    private let context: ModelContext
    private let save: (ModelContext) throws -> Void

    init(
        record: TripRecord,
        planner: TripPlanner,
        reviewer: any CapsuleReviewing,
        context: ModelContext,
        save: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) {
        self.record = record
        details = record.details
        self.planner = planner
        self.reviewer = reviewer
        self.context = context
        self.save = save
    }

    /// Picks up changes made elsewhere, e.g. the trip was edited and repacked.
    func reload() {
        details = record.details
    }

    // MARK: Packing list

    func isChecked(_ key: String) -> Bool {
        details.checkedOff.contains(key)
    }

    /// Ticks an item id or essential name off the packing list, or unticks it.
    func toggleChecked(_ key: String) {
        var updated = details
        if updated.checkedOff.remove(key) == nil {
            updated.checkedOff.insert(key)
        }
        commit(updated)
    }

    /// Leaves an item at home and replans the days without it. During the trip, only the days to come that wore it
    /// change.
    func leaveOut(_ item: Item, closet: [Item], now: Date = .now) async {
        if let today = today(now) {
            let changed = planner.leavingOut([item.id], in: details, closet: closet, profile: profile, today: today)
            let toast = Toast(symbol: "minus.circle", message: "\(item.name) is out of the bag")
            commitDuringTrip(from: details, to: changed, toast: toast, closet: closet, now: now)
            return
        }
        await changeBag(
            packedIDs: details.packedItemIDs.filter { $0 != item.id },
            closet: closet,
            toast: Toast(symbol: "minus.circle", message: "\(item.name) stays home")
        )
    }

    /// Adds closet items to the bag and replans the days with them. During the trip no outfit changes: the pieces
    /// wait under "New in your bag" for a day to wear them.
    func bring(_ items: [Item], closet: [Item], now: Date = .now) async {
        let new = items.filter { !details.packedItemIDs.contains($0.id) }
        guard !new.isEmpty else { return }
        let message = new.count == 1 ? "Packed \(new[0].name.lowercased())" : "Packed \(new.count) pieces"
        let toast = Toast(symbol: "plus.circle", message: message)
        if today(now) != nil {
            let packed = details.packing(new.map(\.id), bought: false)
            commitDuringTrip(from: details, to: packed, toast: toast, closet: closet, now: now)
            return
        }
        await changeBag(packedIDs: details.packedItemIDs + new.map(\.id), closet: closet, toast: toast)
    }

    /// Applies one of the stylist's suggestions. During the trip, like leaving out and bringing by hand: a piece
    /// brought waits under "New in your bag", and only the days to come that wore the piece left out change.
    func apply(_ change: CapsuleReview.Change, closet: [Item], now: Date = .now) async {
        var ids = details.packedItemIDs.filter { $0 != change.leaveOut }
        if let bring = change.bring, !ids.contains(bring) {
            ids.append(bring)
        }
        let names = Dictionary(uniqueKeysWithValues: closet.map { ($0.id, $0.name) })
        let today = today(now)
        let message = switch (change.leaveOut.flatMap { names[$0] }, change.bring.flatMap { names[$0] }) {
        case let (out?, bring?): "Swapped \(out.lowercased()) for \(bring.lowercased())"
        case let (out?, nil): today == nil ? "\(out) stays home" : "\(out) is out of the bag"
        case let (nil, bring?): "Packed \(bring.lowercased())"
        case (nil, nil): "Bag updated"
        }
        let toast = Toast(symbol: "sparkles", message: message)
        let saved: Bool
        if let today {
            var changed = details.packing([change.bring].compactMap(\.self), bought: false)
            if let leaveOut = change.leaveOut {
                changed = planner.leavingOut([leaveOut], in: changed, closet: closet, profile: profile, today: today)
            }
            saved = commitDuringTrip(from: details, to: changed, toast: toast, closet: closet, now: now)
        } else {
            saved = await changeBag(packedIDs: ids, closet: closet, toast: toast)
        }
        // A suggestion that couldn't be saved stays, so it can be applied again.
        if saved, case var .reviewed(current) = review {
            current.changes.removeAll { $0 == change }
            review = .reviewed(current)
        }
    }

    /// Replans the days around `packedIDs`. What the user adds by hand stays through a repack; what they leave out
    /// no longer has to come. False when the trip couldn't be saved.
    @discardableResult
    private func changeBag(packedIDs: [String], closet: [Item], toast: Toast) async -> Bool {
        let before = details
        var edited = details
        let added = Set(packedIDs).subtracting(details.packedItemIDs)
        edited.mustPackItemIDs = details.mustPackItemIDs.union(added).intersection(packedIDs)
        isReplanning = true
        let replanned = await planner.replan(edited, packedIDs: packedIDs, closet: closet, profile: profile)
        isReplanning = false
        guard commitOrRestore(replanned) else {
            // Nothing saved, nothing to take back: the trip on screen is the one in the store.
            self.toast = Toast(symbol: "exclamationmark.triangle", message: "Couldn't save that")
            return false
        }
        var withUndo = toast
        withUndo.undo = { [weak self] in self?.undoOrSay(before) }
        self.toast = withUndo
        return true
    }

    // MARK: New in your bag

    /// A piece bought on the trip joins the bag, as one brought by hand does. False when the trip couldn't be saved;
    /// then nothing changed, and it can be tried again.
    @discardableResult
    func addBought(_ itemID: String, now: Date = .now) -> Bool {
        let packed = details.packing([itemID], bought: true)
        guard packed != details else { return true }
        // Opened from the store check, which has no closet to hand: the store has it.
        let closet: [Item]
        do {
            closet = try context.fetch(FetchDescriptor<ItemRecord>()).map(\.item)
        } catch {
            Logger.trips.error("Couldn't read the closet to add a bought piece: \(String(describing: error))")
            return false
        }
        return commitDuringTrip(from: details, to: packed, toast: nil, closet: closet, now: now)
    }

    /// Puts a packed piece under "New in your bag".
    func wearSoon(_ item: Item) {
        let pending = details.wearingSoon(item.id)
        guard pending != details, commitOrRestore(pending) else { return }
        toast = Toast(symbol: "sparkles", message: "Finding a day for \(item.name.lowercased())")
    }

    /// Takes a piece off "New in your bag"; it stays in the bag.
    func notNow(_ itemID: String) {
        guard commitOrRestore(details.notWearingSoon(itemID)) else { return }
        offers[itemID] = nil
    }

    /// Finds what "New in your bag" offers for each piece waiting there. A piece keeps the slot it was offered,
    /// or the one "Another day" moved on to, while that slot still suits it; otherwise the next one that does.
    func refreshOffers(closet: [Item], now: Date = .now) {
        guard let today = today(now) else {
            offers = [:]
            return
        }
        let itemsByID = Dictionary(closet.map { ($0.id, $0) }) { first, _ in first }
        var refreshed: [String: Offer] = [:]
        for id in details.pendingWearSoon {
            guard let piece = itemsByID[id] else { continue }
            let start = if case let .slot(offered)? = offers[id] {
                offered.slot
            } else {
                0
            }
            refreshed[id] = offer(for: piece, closet: closet, today: today, startingAt: start)
        }
        offers = refreshed
    }

    /// The next slot after the one offered that the piece suits, coming back round to the first.
    func anotherDay(for item: Item, closet: [Item], now: Date = .now) {
        guard let today = today(now), case let .slot(offered)? = offers[item.id] else { return }
        let next = offer(for: item, closet: closet, today: today, startingAt: offered.slot + 1)
        offers[item.id] = next
        if next == .slot(offered) {
            toast = Toast(symbol: "calendar", message: "No other day works for it yet")
        }
    }

    /// Wears the piece in the outfit offered for its slot, and changes that slot only. The offer is checked again
    /// first: when the days changed since it was made, the card shows what fits now instead.
    func useOffer(for item: Item, closet: [Item], now: Date = .now) {
        guard let today = today(now), case let .slot(offered)? = offers[item.id],
              let planned = details.outfits[safe: offered.slot]
        else { return }
        let found = offer(for: item, closet: closet, today: today, startingAt: offered.slot)
        guard found == .slot(offered) else {
            offers[item.id] = found
            let message = found == .nothingFits ? "It doesn't go with any day now" : "Here's where it fits now"
            toast = Toast(symbol: "calendar", message: "Your days changed. \(message).")
            return
        }
        let dressed = TripPlanner.dressing(offered.slot, in: details, with: offered.outfit.outfit, profile: profile)
        let saved = commitDuringTrip(
            from: details,
            to: TripPlanner.markingRepeats(in: dressed.notWearingSoon(item.id), items: closet),
            toast: Toast(symbol: "tshirt", message: "Wearing it \(Self.when(planned, today: today))"),
            closet: closet,
            now: now
        )
        if saved {
            offers[item.id] = nil
        }
    }

    private func offer(for piece: Item, closet: [Item], today: Int, startingAt start: Int) -> Offer {
        planner.soonestSlot(
            for: piece,
            in: details,
            closet: closet,
            profile: profile,
            today: today,
            startingAt: start
        ).map(Offer.slot) ?? .nothingFits
    }

    // MARK: Stylist review

    func askForReview(closet: [Item], unit: TemperatureUnit) async {
        review = .loading
        do {
            review = try await .reviewed(reviewer.review(details, closet: closet, unit: unit))
        } catch {
            review = .failed((error as? ClaudeError)?.userMessage ?? "The stylist couldn't answer. Try again.")
        }
    }

    // MARK: Debrief

    func saveDebrief(wornItemIDs: Set<String>, on date: Date = .now) {
        var updated = details
        updated.debrief = TripDebrief(wornItemIDs: wornItemIDs.intersection(details.packedItemIDs), completedAt: date)
        commit(updated)
    }

    /// Share of packed items that were worn, once the debrief is done.
    var wornShare: Double? {
        guard let debrief = details.debrief, !details.packedItemIDs.isEmpty else { return nil }
        return Double(debrief.wornItemIDs.count) / Double(details.packedItemIDs.count)
    }

    // MARK: Storage

    /// The day of the trip it is, while the trip is on.
    private func today(_ now: Date) -> Int? {
        details.phase(now: now) == .ongoing ? details.dayIndex(of: now) : nil
    }

    private var profile: StyleProfile {
        FeedbackRecorder(context: context).profile()
    }

    /// Saves an edit made during the trip, from the trip as it is now. When it can't be saved, the trip is left as
    /// it was. Its Undo takes back this edit only, from whatever the trip holds by then.
    @discardableResult
    private func commitDuringTrip(
        from before: TripDetails,
        to after: TripDetails,
        toast: Toast?,
        closet: [Item],
        now: Date
    ) -> Bool {
        let after = recounted(after, from: before, closet: closet)
        guard commitOrRestore(after) else { return false }
        if var toast {
            toast.undo = { [weak self] in self?.undo(from: before, to: after, closet: closet, now: now) }
            self.toast = toast
        }
        return true
    }

    private func undo(from before: TripDetails, to after: TripDetails, closet: [Item], now: Date) {
        var undone = details.undoing(from: before, to: after)
        // A piece taken back out may have been planned into a day since: that day is dressed again without it.
        let takenOut = Set(details.packedItemIDs).subtracting(undone.packedItemIDs)
        if !takenOut.isEmpty, let today = today(now) {
            undone = planner.leavingOut(takenOut, in: undone, closet: closet, profile: profile, today: today)
        }
        undoOrSay(recounted(TripPlanner.markingRepeats(in: undone, items: closet), from: details, closet: closet))
    }

    /// Saves what Undo put back; when it can't be saved, the trip stays as it was and says so.
    private func undoOrSay(_ undone: TripDetails) {
        if !commitOrRestore(undone) {
            toast = Toast(symbol: "exclamationmark.triangle", message: "Couldn't undo that")
        }
    }

    /// The bag changed without a replan: the headline's outfit count is worked out again for it.
    private func recounted(_ updated: TripDetails, from before: TripDetails, closet: [Item]) -> TripDetails {
        guard Set(updated.packedItemIDs) != Set(before.packedItemIDs) else { return updated }
        var recounted = updated
        recounted.outfitCount = planner.outfitCount(of: updated, closet: closet, profile: profile)
        return recounted
    }

    /// Saves `updated`; when it can't be saved, the trip is left as it was.
    private func commitOrRestore(_ updated: TripDetails) -> Bool {
        let before = details
        guard commit(updated) else {
            details = before
            record.details = before
            return false
        }
        return true
    }

    @discardableResult
    private func commit(_ updated: TripDetails) -> Bool {
        details = updated
        record.details = updated
        do {
            try save(context)
            return true
        } catch {
            Logger.trips.error("Couldn't save the trip: \(String(describing: error))")
            return false
        }
    }
}

// MARK: Day plan

extension TripModel {
    func alternatives(to index: Int, closet: [Item]) -> [ScoredOutfit] {
        guard let planned = details.outfits[safe: index] else { return [] }
        return planner.alternatives(to: planned, in: details, closet: closet, profile: profile)
    }

    /// Replaces one planned outfit with another from the bag, or dresses a slot the bag had nothing for. An outfit
    /// already worn stays: it's what was worn, and its wear (and any photo of it) is logged under it. A piece waiting
    /// under "New in your bag" that the outfit wears has found its day: it comes off the list, with its offer.
    func swap(_ index: Int, to outfit: Outfit, closet: [Item]) {
        guard let planned = details.outfits[safe: index], planned.wornOn == nil else { return }
        let wearing = Set(outfit.allItems.map(\.id))
        let placed = details.wearSoon.filter(wearing.contains)
        let swapped = placed.reduce(TripPlanner.dressing(index, in: details, with: outfit, profile: profile)) {
            $0.notWearingSoon($1)
        }
        guard commitOrRestore(TripPlanner.markingRepeats(in: swapped, items: closet)) else {
            toast = Toast(symbol: "exclamationmark.triangle", message: "Couldn't save that")
            return
        }
        placed.forEach { offers[$0] = nil }
        toast = Toast(symbol: "arrow.triangle.2.circlepath", message: "Outfit swapped")
    }

    /// Trip mode: logs a planned outfit as worn, which also counts toward each piece's wear history.
    func wear(_ index: Int, itemsByID: [String: Item], on date: Date = .now) {
        guard let planned = details.outfits[safe: index], planned.wornOn == nil else { return }
        var updated = details
        updated.outfits[index].wornOn = date
        if let outfit = Outfit(orderedIDs: planned.itemIDs, item: { itemsByID[$0] }), !outfit.allItems.isEmpty {
            let entry = FeedbackRecorder(context: context).wear(outfit, occasion: planned.occasion, on: date)
            updated.outfits[index].wearID = entry.wearID
        }
        commit(updated)
        toast = Toast(symbol: "checkmark.circle.fill", message: "Logged as worn")
    }
}

extension TripModel {
    /// When a slot comes, from day `today`: "tonight", "tomorrow", "on Day 5".
    static func when(_ planned: PlannedOutfit, today: Int) -> String {
        switch planned.dayIndex - today {
        case 0: [.date, .formal].contains(planned.occasion) ? "tonight" : "today"
        case 1: "tomorrow"
        default: "on Day \(planned.dayIndex + 1)"
        }
    }
}
