import FitEngine
import os
import SwiftData
import SwiftUI

/// A packed trip: the headline, today's outfit while traveling, the day-by-day plan and the packing list.
struct TripDetailView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(\.modelContext) private var modelContext
    let trip: TripRecord
    @State private var model: TripModel?

    var body: some View {
        Group {
            if let model {
                TripDetailContent(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(trip.name)
        .editorialCanvas()
        .task {
            if let model {
                // A piece bought from the Closet's store check may have joined the bag meanwhile.
                if !model.isReplanning {
                    model.reload()
                }
            } else {
                model = dependencies.makeTripModel(trip, context: modelContext)
            }
        }
    }
}

private struct TripDetailContent: View {
    enum Tab: String, CaseIterable {
        case days = "Days"
        case packing = "Packing list"
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    @Bindable var model: TripModel
    @Query private var records: [ItemRecord]
    @Query private var profiles: [StyleProfileRecord]
    @State private var tab = Tab.days
    @State private var swapping: SwapTarget?
    @State private var isEditing = false
    @State private var isDebriefing = false
    @State private var isCheckingAPurchase = false

    var body: some View {
        let recordsByID = Dictionary(uniqueKeysWithValues: records.map { ($0.itemID, $0) })
        let itemsByID = recordsByID.mapValues(\.item)
        let details = model.details

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                TripHeadline(details: details, itemsByID: itemsByID)
                if details.phase() == .ongoing, let today = details.dayIndex() {
                    todaySection(day: today, itemsByID: itemsByID, recordsByID: recordsByID)
                    newInYourBag(today: today, recordsByID: recordsByID)
                }
                if details.phase() == .finished || details.debrief != nil {
                    DebriefCard(model: model) { isDebriefing = true }
                }
                Picker("View", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)

                switch tab {
                case .days:
                    ForEach(details.days.indices, id: \.self) { day in
                        daySection(day, itemsByID: itemsByID, recordsByID: recordsByID)
                    }
                case .packing:
                    TripPackingList(model: model, recordsByID: recordsByID)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 80)
            .animation(.spring(duration: 0.4), value: model.details)
        }
        .overlay {
            if model.isReplanning {
                ProgressView().controlSize(.large).tint(Theme.terracotta)
            }
        }
        .task(id: OfferInputs(details: details, closet: Array(itemsByID.values))) {
            model.refreshOffers(closet: records.map(\.item))
        }
        .toast(model.toast) { model.toast = nil }
        .toolbar {
            Menu("Trip options", systemImage: "ellipsis.circle") {
                if details.phase() == .ongoing {
                    Button("Bought something", systemImage: "bag") { isCheckingAPurchase = true }
                }
                Button("Edit trip", systemImage: "pencil") { isEditing = true }
                Button("What did I wear?", systemImage: "checklist") { isDebriefing = true }
                Button("Delete trip", systemImage: "trash", role: .destructive) { delete() }
            }
        }
        .sheet(isPresented: $isEditing) {
            TripWizardView(editing: model.record) { _ in model.reload() }
        }
        .sheet(isPresented: $isDebriefing) {
            DebriefView(model: model, recordsByID: recordsByID)
        }
        .sheet(item: $swapping) { target in
            SwapSheet(model: model, index: target.index, recordsByID: recordsByID)
        }
        .sheet(isPresented: $isCheckingAPurchase) { StoreCheckView(trip: model) }
    }

    /// Pieces added during the trip, each with the soonest day it goes in an outfit.
    @ViewBuilder
    private func newInYourBag(today: Int, recordsByID: [String: ItemRecord]) -> some View {
        let pending = model.details.pendingWearSoon.compactMap { recordsByID[$0]?.item }
        if !pending.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionTitle(text: "New in your bag")
                ForEach(pending) { item in
                    WearSoonCard(model: model, item: item, today: today, recordsByID: recordsByID)
                }
            }
        }
    }

    private func todaySection(
        day: Int,
        itemsByID: [String: Item],
        recordsByID: [String: ItemRecord]
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(text: "Today in \(model.details.stop(forDay: day)?.place.name ?? "transit")")
            ForEach(outfitIndices(onDay: day), id: \.self) { index in
                TripOutfitCard(
                    planned: model.details.outfits[index],
                    details: model.details,
                    itemsByID: itemsByID,
                    recordsByID: recordsByID,
                    wardrobe: wardrobe,
                    canWear: true,
                    onSwap: { swapping = SwapTarget(index: index) },
                    onWear: { model.wear(index, itemsByID: itemsByID) }
                )
            }
            Button("Bought something", systemImage: "bag") { isCheckingAPurchase = true }
                .buttonStyle(.pill(.quiet))
        }
    }

    private func daySection(_ day: Int, itemsByID: [String: Item], recordsByID: [String: ItemRecord]) -> some View {
        let plan = model.details.days[day]
        let isPast = model.details.hasBegun(day: day)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Day \(day + 1)")
                    .font(Theme.title(20))
                    .foregroundStyle(Theme.ink)
                Text("\(plan.date.tripDay) · \(model.details.stop(forDay: day)?.place.name ?? "")")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                Spacer(minLength: 0)
            }
            Label(plan.weather.summary(in: temperatureUnit.unit), systemImage: plan.weather.symbolName)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            ForEach(outfitIndices(onDay: day), id: \.self) { index in
                TripOutfitCard(
                    planned: model.details.outfits[index],
                    details: model.details,
                    itemsByID: itemsByID,
                    recordsByID: recordsByID,
                    wardrobe: wardrobe,
                    canWear: isPast,
                    onSwap: { swapping = SwapTarget(index: index) },
                    onWear: { model.wear(index, itemsByID: itemsByID, on: model.details.wearDate(forDay: day)) }
                )
            }
        }
    }

    /// Whose dress codes the cards rate the outfits by.
    private var wardrobe: Wardrobe? {
        profiles.first?.profile.preferences.wardrobe
    }

    private func outfitIndices(onDay day: Int) -> [Int] {
        model.details.outfits.indices.filter { model.details.outfits[$0].dayIndex == day }
    }

    private func delete() {
        modelContext.delete(model.record)
        do {
            try modelContext.save()
        } catch {
            Logger.trips.error("Couldn't delete the trip: \(String(describing: error))")
        }
        dismiss()
    }
}

// MARK: Headline

private struct TripHeadline: View {
    let details: TripDetails
    let itemsByID: [String: Item]

    var body: some View {
        let tooCold = details.outfits.count(where: \.isTooCold)
        VStack(alignment: .leading, spacing: 10) {
            Text("\(details.dateRange) · \(details.dayCountText)")
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
            Text(details.bagSummary(separator: " → "))
                .font(Theme.display(30))
                .foregroundStyle(Theme.ink)
            let uncoveredNotes = details.uncoveredNotes()
            if uncoveredNotes.isEmpty {
                Label(
                    // "Occasions", not outfits: the line above counts the outfits the bag can make.
                    "Every occasion is dressed: \(details.outfits.count) across \(details.dayCountText)",
                    systemImage: "checkmark.seal"
                )
                .font(.subheadline)
                .foregroundStyle(Theme.sageInk)
            }
            ForEach(uncoveredNotes, id: \.self) { note in
                Label(note, systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(Theme.terracotta)
            }
            if tooCold > 0 {
                Label(
                    "\(tooCold) plan\(tooCold == 1 ? " is" : "s are") colder than anything in your closet. A winter "
                        + "coat would cover \(tooCold == 1 ? "it" : "them").",
                    systemImage: "thermometer.snowflake"
                )
                .font(.subheadline)
                .foregroundStyle(Theme.terracotta)
            }
            if let repeats = TripPlanner.repeatsNote(for: details, itemsByID: itemsByID) {
                Label(repeats, systemImage: "arrow.uturn.backward")
                    .font(.subheadline)
                    .foregroundStyle(Theme.butterInk)
            }
            HStack(spacing: 6) {
                Badge(text: details.luggage.title)
                Badge(text: details.laundry.title, tint: (Theme.butter, Theme.butterInk))
            }
        }
        .card(padding: 20)
    }
}

// MARK: Outfit card

/// One planned outfit: occasion, flat-lay, swap and (in trip mode) wear.
private struct TripOutfitCard: View {
    let planned: PlannedOutfit
    let details: TripDetails
    let itemsByID: [String: Item]
    let recordsByID: [String: ItemRecord]
    /// Whose dress codes the outfit is rated by.
    let wardrobe: Wardrobe?
    let canWear: Bool
    let onSwap: () -> Void
    let onWear: () -> Void
    @State private var selection: OutfitSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Badge(text: planned.occasion.title, tint: Theme.tint(for: planned.occasion))
            let profile = StyleProfile.wardrobeOnly(wardrobe)
            if let scored = TripPlanner.scored(planned, in: details, itemsByID: itemsByID, profile: profile) {
                TripWearReader(planned: planned, outfitID: scored.outfit.id) { wear in
                    // Worn: this wear's own photo, which the control below adds or removes. Not worn yet: the
                    // latest photo kept of the outfit, from whenever it was worn before.
                    OutfitLook(
                        outfit: scored.outfit,
                        image: { recordsByID[$0]?.cutout },
                        height: 200,
                        entry: wear,
                        onOpen: {
                            // Explained by what the card's rating was scored with, less the weather: the
                            // card shows the day's range, and the plan dressed it for the middle of that.
                            selection = OutfitSelection(
                                outfit: scored.outfit,
                                occasion: planned.occasion,
                                context: TripPlanner.context(for: planned, in: details, profile: profile),
                                explainsWeather: false
                            )
                        }
                    )
                }
                Text(OutfitCard.title(for: scored.outfit))
                    .font(Theme.title(17))
                    .foregroundStyle(Theme.ink)
                OutfitPiecesCaption(outfit: scored.outfit)
                // Never the warmth reason here: the outfit may be one swapped in by hand, not picked for warmth.
                if let layerNote = StyleSummary.layerNote(for: scored.outfit) {
                    LayerNoteLine(text: layerNote)
                }
                if planned.repeatsAPiece {
                    Badge(
                        text: "Repeats \(TripPlanner.repeatedPiece(in: planned, of: details, itemsByID: itemsByID))",
                        tint: (Theme.butter, Theme.butterInk)
                    )
                }
                HStack(spacing: 10) {
                    // What was worn stays as it was: its wear, and any photo of it, are logged under it.
                    if planned.wornOn == nil {
                        Button("Swap", systemImage: "arrow.triangle.2.circlepath", action: onSwap)
                            .buttonStyle(.pill(.quiet))
                    }
                    Spacer()
                    if planned.wornOn != nil {
                        Label("Worn", systemImage: "checkmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.sageInk)
                    } else if canWear {
                        Button("Wear this", systemImage: "tshirt", action: onWear)
                            .buttonStyle(.pill(.primary))
                    }
                }
                TripWearReader(planned: planned, outfitID: scored.outfit.id) { wear in
                    if let wear {
                        WearPhotoButton(entry: wear)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            } else if details.phase() == .ongoing, planned.wornOn == nil {
                // Nothing replans during the trip: a day left bare by a piece taken out is dressed by hand, from
                // whatever the bag holds now.
                Text("Nothing planned for this.")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
                Button("Choose an outfit", systemImage: "tshirt", action: onSwap)
                    .buttonStyle(.pill(.quiet))
            } else {
                Text("Nothing in the bag suits this. Add a piece from the packing list, or ask the stylist.")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .card()
        .sheet(item: $selection) {
            OutfitDetailView(
                outfit: $0.outfit, occasion: $0.occasion, context: $0.context, explainsWeather: $0.explainsWeather
            )
        }
    }
}

// MARK: Swap

private struct SwapSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: TripModel
    let index: Int
    let recordsByID: [String: ItemRecord]

    var body: some View {
        let alternatives = model.alternatives(to: index, closet: recordsByID.values.map(\.item))
        // A day with nothing planned has no outfit for another to be "else" to.
        let isBare = model.details.outfits[safe: index]?.itemIDs.isEmpty ?? false
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if alternatives.isEmpty {
                        Text(
                            "Nothing \(isBare ? "" : "else ")in the bag works for this. "
                                + "Add a piece from the packing list."
                        )
                        .font(.callout)
                        .foregroundStyle(Theme.inkMuted)
                        .card()
                    }
                    ForEach(alternatives) { alternative in
                        VStack(alignment: .leading, spacing: 12) {
                            OutfitCollage(outfit: alternative.outfit, image: { recordsByID[$0]?.cutout }, height: 180)
                            Text(OutfitCard.title(for: alternative.outfit))
                                .font(Theme.title(17))
                                .foregroundStyle(Theme.ink)
                            OutfitPiecesCaption(outfit: alternative.outfit)
                            Button("Use this outfit") {
                                model.swap(index, to: alternative.outfit, closet: recordsByID.values.map(\.item))
                                dismiss()
                            }
                            .buttonStyle(.pill(.primary))
                        }
                        .card()
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 24)
            }
            .editorialCanvas()
            .navigationTitle("From your bag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// What "New in your bag" is worked out from: refreshed when the bag, the plan or the closet changes, or a piece in
/// the bag is edited, not when a piece is ticked off.
struct OfferInputs: Equatable {
    let wearSoon: [String]
    let packedItemIDs: [String]
    let outfits: [PlannedOutfit]
    let closetCount: Int
    /// The pieces in the bag, those waiting under "New in your bag" among them, by id: a new color or warmth can
    /// change which day suits a waiting piece, or what goes with it.
    let bag: [Item]

    init(details: TripDetails, closet: [Item]) {
        wearSoon = details.wearSoon
        packedItemIDs = details.packedItemIDs
        outfits = details.outfits
        closetCount = closet.count
        let inBag = Set(details.packedItemIDs + details.wearSoon)
        bag = closet.filter { inBag.contains($0.id) }.sorted { $0.id < $1.id }
    }

    /// `Item ==` is identity, so the pieces are compared by their tags.
    static func == (lhs: OfferInputs, rhs: OfferInputs) -> Bool {
        lhs.wearSoon == rhs.wearSoon && lhs.packedItemIDs == rhs.packedItemIDs && lhs.outfits == rhs.outfits
            && lhs.closetCount == rhs.closetCount && lhs.bag.count == rhs.bag.count
            && zip(lhs.bag, rhs.bag).allSatisfy { $0.hasSameTags(as: $1) }
    }
}

/// The planned outfit being swapped, as a sheet item.
private struct SwapTarget: Identifiable {
    let index: Int

    var id: Int {
        index
    }
}
