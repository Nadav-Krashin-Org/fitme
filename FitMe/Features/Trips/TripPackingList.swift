import FitEngine
import SwiftUI

/// What goes in the bag: the stylist's review, packed pieces by category, and counted essentials, each ticked off
/// while packing.
struct TripPackingList: View {
    @Bindable var model: TripModel
    let recordsByID: [String: ItemRecord]
    @State private var isAdding = false

    /// "19 pieces from your closet and 3 essentials", so the number here agrees with the trip's "19 pieces".
    /// `missing` are packed pieces since deleted from the closet: the headline still counts them, so this says so.
    static func checklistBreakdown(pieces: Int, essentials: Int, missing: Int = 0) -> String {
        var line = "\(pieces) \(pieces == 1 ? "piece" : "pieces") from your closet"
        if essentials > 0 {
            line += " and \(essentials) \(essentials == 1 ? "essential" : "essentials")"
        }
        return missing > 0 ? line + ". \(missing) more \(missing == 1 ? "is" : "are") no longer in your closet." : line
    }

    var body: some View {
        let closet = recordsByID.values.map(\.item)
        let packed = model.details.packedItemIDs.compactMap { recordsByID[$0]?.item }
        let essentials = Essentials.checklist(for: model.details)
        let keys = packed.map(\.id) + essentials.map(\.name)
        let done = keys.count(where: model.isChecked)
        let bought = packed.filter { model.details.boughtOnTrip.contains($0.id) }
        let isUnderway = model.details.phase() == .ongoing

        VStack(alignment: .leading, spacing: 22) {
            CapsuleReviewCard(model: model, recordsByID: recordsByID)

            VStack(alignment: .leading, spacing: 8) {
                Text("\(done) of \(keys.count) packed")
                    .font(Theme.title(18))
                    .foregroundStyle(Theme.ink)
                // The trip's headline counts the pieces from the closet; this list also has the essentials.
                Text(Self.checklistBreakdown(
                    pieces: packed.count,
                    essentials: essentials.count,
                    missing: model.details.packedItemIDs.count - packed.count
                ))
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                ProgressView(value: Double(done), total: Double(max(keys.count, 1)))
                    .tint(Theme.sageInk)
            }

            ForEach(ItemCategory.allCases, id: \.self) { category in
                let items = packed.filter { $0.category == category && !bought.contains($0) }
                if !items.isEmpty {
                    section(category.title, items: items, closet: closet, isUnderway: isUnderway)
                }
            }
            if !bought.isEmpty {
                section("Bought on the trip", items: bought, closet: closet, isUnderway: isUnderway)
            }

            Button {
                isAdding = true
            } label: {
                Label("Add from closet", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill(.quiet))

            VStack(alignment: .leading, spacing: 4) {
                Text("ESSENTIALS")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.bottom, 4)
                ForEach(essentials, id: \.name) { essential in
                    CheckRow(isChecked: model.isChecked(essential.name)) {
                        model.toggleChecked(essential.name)
                    } label: {
                        Text("\(essential.name) × \(essential.count)")
                            .foregroundStyle(Theme.ink)
                    }
                }
            }
            .card()
        }
        .sheet(isPresented: $isAdding) {
            let packedIDs = Set(model.details.packedItemIDs)
            ItemPickerSheet(
                title: "Add to the bag",
                note: isUnderway
                    ? "Tap what you have with you. Your plans stay as they are, and FitMe finds a day for each piece."
                    : "Tap everything you want to bring. FitMe replans the days with it, and keeps it if you repack.",
                items: closet.filter { $0.category.isStyled && !packedIDs.contains($0.id) },
                recordsByID: recordsByID,
                confirmTitle: { $0 == 0 ? "Add to the bag" : "Add \($0) to the bag" },
                onConfirm: { ids in
                    Task { await model.bring(closet.filter { ids.contains($0.id) }, closet: closet) }
                }
            )
        }
    }

    private func section(_ title: String, items: [Item], closet: [Item], isUnderway: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkMuted)
                .padding(.bottom, 4)
            ForEach(items) { item in
                itemRow(item, closet: closet, isUnderway: isUnderway)
            }
        }
        .card()
    }

    /// Tap to tick off, swipe left to leave at home, press and hold to see the piece. During the trip, Wear it soon
    /// puts a piece under "New in your bag" to find it a day.
    private func itemRow(_ item: Item, closet: [Item], isUnderway: Bool) -> some View {
        let leaveOut: () -> Void = { Task { await model.leaveOut(item, closet: closet) } }
        // Away from home, a piece isn't left there: it comes out of the bag.
        let leaveOutTitle = isUnderway ? "Take out of the bag" : "Leave at home"
        return SwipeActionRow(title: leaveOutTitle, systemImage: "minus.circle", action: leaveOut) {
            CheckRow(isChecked: model.isChecked(item.id)) {
                model.toggleChecked(item.id)
            } label: {
                HStack(spacing: 12) {
                    ItemThumbnail(item: item, image: recordsByID[item.id]?.cutout, size: 48)
                    Text(item.name).foregroundStyle(Theme.ink)
                }
            }
            .contextMenu {
                if isUnderway, item.category.isStyled, !model.details.wearSoon.contains(item.id) {
                    Button("Wear it soon", systemImage: "sparkles") { model.wearSoon(item) }
                }
                Button(leaveOutTitle, systemImage: "minus.circle", action: leaveOut)
            } preview: {
                ItemPreview(
                    item: item,
                    image: recordsByID[item.id]?.cutout,
                    details: OutfitDetailView.details(of: item),
                    note: (Self.plannedText(model.details.plannedDayNumbers(wearing: item.id)), "calendar")
                )
            }
        }
    }

    /// Under a packed piece up close: the days whose planned outfits wear it.
    private static func plannedText(_ dayNumbers: [Int]) -> String {
        switch dayNumbers.count {
        case 0: "Not planned for any day yet"
        case 1: "Planned for day \(dayNumbers[0])"
        default: "Planned for days " + dayNumbers.map(String.init).formatted(.list(type: .and))
        }
    }
}

/// A tappable row with a checkbox on the trailing edge.
private struct CheckRow<Label: View>: View {
    let isChecked: Bool
    let action: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Button(action: action) {
            HStack {
                label
                Spacer(minLength: 8)
                Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isChecked ? Theme.sageInk : Theme.line)
                    .contentTransition(.symbolEffect(.replace))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

// MARK: Stylist review

private struct CapsuleReviewCard: View {
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    let model: TripModel
    let recordsByID: [String: ItemRecord]

    var body: some View {
        let closet = recordsByID.values.map(\.item)
        VStack(alignment: .leading, spacing: 12) {
            Label("Stylist check", systemImage: "sparkles")
                .font(Theme.title(18))
                .foregroundStyle(Theme.ink)
            switch model.review {
            case .idle:
                Text(
                    "Claude looks over the whole bag against your days: anything missing, a day that needs a "
                        + "better outfit, or something you could leave at home."
                )
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
                Button("Check my bag") { Task { await model.askForReview(closet: closet, unit: temperatureUnit.unit) } }
                    .buttonStyle(.pill(.accent))
            case .loading:
                HStack(spacing: 10) {
                    ProgressView().tint(Theme.terracotta)
                    Text("The stylist is going through your bag…")
                        .font(.callout)
                        .foregroundStyle(Theme.inkMuted)
                }
            case let .reviewed(review):
                Text(review.verdict)
                    .font(.callout)
                    .foregroundStyle(Theme.ink)
                ForEach(review.changes) { change in
                    changeRow(change, closet: closet)
                }
            case let .failed(message):
                Text(message).font(.callout).foregroundStyle(Theme.terracotta)
                Button("Try again") { Task { await model.askForReview(closet: closet, unit: temperatureUnit.unit) } }
                    .buttonStyle(.pill(.quiet))
            }
        }
        .card()
    }

    private func changeRow(_ change: CapsuleReview.Change, closet: [Item]) -> some View {
        let name = { (id: String?) in id.flatMap { recordsByID[$0]?.item.name } }
        let title = switch (name(change.leaveOut), name(change.bring)) {
        case let (out?, bring?): "Swap \(out.lowercased()) for \(bring.lowercased())"
        case let (out?, nil): "Leave \(out.lowercased()) at home"
        case let (nil, bring?): "Bring \(bring.lowercased())"
        case (nil, nil): "Change the bag"
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text(change.why)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
            Button("Apply") { Task { await model.apply(change, closet: closet) } }
                .buttonStyle(.pill(.quiet))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.canvas, in: .rect(cornerRadius: 16, style: .continuous))
    }
}

// MARK: Debrief

/// After the trip: how much of the bag got worn, or a prompt to say.
struct DebriefCard: View {
    let model: TripModel
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let share = model.wornShare, let debrief = model.details.debrief {
                Text("You wore \(debrief.wornItemIDs.count) of \(model.details.packedItemIDs.count) pieces")
                    .font(Theme.title(20))
                    .foregroundStyle(Theme.ink)
                ProgressView(value: share).tint(share >= 0.9 ? Theme.sageInk : Theme.terracotta)
                Text(
                    share >= 0.9
                        ? "Nothing wasted. FitMe will pack like this again."
                        : "Pieces that came home unworn are less likely to be packed next time."
                )
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
                Button("Edit", action: onOpen).buttonStyle(.pill(.quiet))
            } else {
                Text("Back home? Tell FitMe what you actually wore.")
                    .font(Theme.title(18))
                    .foregroundStyle(Theme.ink)
                Text("It learns which pieces earn their place in the bag.")
                    .font(.callout)
                    .foregroundStyle(Theme.inkMuted)
                Button("What did I wear?", action: onOpen).buttonStyle(.pill(.accent))
            }
        }
        .card()
    }
}

struct DebriefView: View {
    @Environment(\.dismiss) private var dismiss
    let model: TripModel
    let recordsByID: [String: ItemRecord]
    @State private var worn: Set<String>

    init(model: TripModel, recordsByID: [String: ItemRecord]) {
        self.model = model
        self.recordsByID = recordsByID
        // Start from the last answer, or from what trip mode logged as worn.
        _worn = State(initialValue: model.details.debrief?.wornItemIDs ?? model.details.plannedWornItemIDs)
    }

    var body: some View {
        let packed = model.details.packedItemIDs.compactMap { recordsByID[$0]?.item }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Tap everything you wore at least once.")
                        .font(.callout)
                        .foregroundStyle(Theme.inkMuted)
                    ItemSelectionGrid(items: packed, recordsByID: recordsByID, selection: $worn, dimsUnselected: true)
                }
                .padding(Theme.gutter)
            }
            .editorialCanvas()
            .navigationTitle("What did you wear?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.saveDebrief(wornItemIDs: worn)
                        dismiss()
                    }
                }
            }
        }
    }
}
