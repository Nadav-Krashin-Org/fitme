import FitEngine
import SwiftData
import SwiftUI

/// Every piece of an outfit, in the order you'd put them on, each opening its item. When `swapping` is given (on
/// Today), each piece can be swapped for another from the closet, and an extra can also be left off.
struct OutfitDetailView: View {
    /// Where swap options come from and where a swap goes.
    struct Swapping {
        /// Versions of the outfit with this piece changed, best first.
        let options: (_ piece: Item, _ outfit: Outfit) -> [ScoredOutfit]
        /// Versions of the outfit with an extra of a kind it doesn't wear, best first.
        let additions: (_ kind: ItemCategory, _ outfit: Outfit) -> [ScoredOutfit]
        /// Replaces `from` with the swapped version wherever the outfit came from.
        let apply: (_ from: Outfit, _ to: ScoredOutfit) -> Void
        /// Whether the outfit is still where it came from. It can leave while its detail is open (a piece of it
        /// edited from here and sent to the laundry), and then a swap would have nowhere to go.
        var isCurrent: (_ outfit: Outfit) -> Bool = { _ in true }
        /// Whether a piece's row has a Swap button. The piece "Outfits with this" was asked for has none.
        var offersSwaps: (_ piece: Item) -> Bool = { _ in true }

        /// What a piece's row decides its Swap button by: the outfit is still where it came from, and the piece may
        /// be swapped.
        func offersSwap(of piece: Item, in outfit: Outfit) -> Bool {
            isCurrent(outfit) && offersSwaps(piece)
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dependencies) private var dependencies
    /// Missing only in a preview, which has no try-on either.
    @Environment(AIConsentModel.self) private var consent: AIConsentModel?
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    @Query private var records: [ItemRecord]
    var occasion: Occasion?
    /// The day and occasion the outfit was suggested for, where that is known (Today, "Outfits with this", a trip
    /// day): what its explanation is judged against. A saved or worn outfit, or one from the chat, has none.
    var context: OutfitContext?
    /// False on a trip day: its card shows the day's weather, and the plan dressed it for the middle of that.
    var explainsWeather = true
    /// Set for one of the closest outfits a closet makes to an occasion it can't dress (`ScoredOutfit.standIn`):
    /// what keeps it from that occasion, said first. `context` is then the occasion it was found as.
    var shortfall: String?
    var swapping: Swapping?
    /// The swaps on offer: none once the outfit is no longer where it came from.
    private var offered: Swapping? {
        swapping.flatMap { $0.isCurrent(outfit) ? $0 : nil }
    }

    @State private var outfit: Outfit
    /// The piece whose replacements are showing.
    @State private var swappingPiece: Item?
    /// The kind of extra whose choices are showing under "Add a …".
    @State private var addingKind: ItemCategory?
    /// "See it on me": only where try-on shows and this build can draw one.
    @State private var tryOn: TryOnModel?
    /// The scrolling area's size: a try-on's picture is sized from it.
    @State private var room = CGSize.zero

    init(
        outfit: Outfit,
        occasion: Occasion? = nil,
        context: OutfitContext? = nil,
        explainsWeather: Bool = true,
        shortfall: String? = nil,
        swapping: Swapping? = nil
    ) {
        _outfit = State(initialValue: outfit)
        self.occasion = occasion
        self.context = context
        self.explainsWeather = explainsWeather
        self.shortfall = shortfall
        self.swapping = swapping
    }

    var body: some View {
        let recordsByID = Dictionary(uniqueKeysWithValues: records.map { ($0.itemID, $0) })

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    OutfitLook(outfit: outfit, image: { recordsByID[$0]?.cutout }, height: 280)
                    if let tryOn {
                        // Right under the collage and never over it, so no piece is hidden: "See it on me", then the
                        // wait, the picture or the failure in its place.
                        TryOnSection(
                            model: tryOn,
                            room: CGSize(width: room.width - 2 * Theme.gutter, height: room.height),
                            close: { dismiss() }
                        )
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        if let occasion {
                            Badge(text: occasion.title, tint: Theme.tint(for: occasion))
                        }
                        Text(OutfitCard.title(for: outfit))
                            .font(Theme.title(22))
                            .foregroundStyle(Theme.ink)
                        if let layers = Self.howToWear(outfit) {
                            Text(layers)
                                .font(.callout)
                                .foregroundStyle(Theme.inkMuted)
                        }
                        // From the outfit as it is now, so a swap or an edited piece changes what is said.
                        if let why = OutfitExplanation.text(
                            for: outfit,
                            context: context,
                            sayingWeather: explainsWeather,
                            unit: temperatureUnit.unit,
                            shortfall: shortfall
                        ) {
                            Text(why)
                                .font(.callout)
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(outfit.wearingOrder) { item in
                            pieceRow(item, record: recordsByID[item.id])
                            if let swapping = offered, swappingPiece == item {
                                options(
                                    swapping.options(item, outfit),
                                    of: item.category,
                                    replacing: item,
                                    swapping: swapping,
                                    recordsByID: recordsByID
                                )
                            }
                        }
                        if let swapping = offered {
                            additions(swapping: swapping, recordsByID: recordsByID)
                        } else if swapping != nil {
                            Text(
                                "This outfit is no longer one of the suggestions, so its pieces can't be swapped "
                                    + "here."
                            )
                            .font(.footnote)
                            .foregroundStyle(Theme.inkMuted)
                            .padding(.top, 8)
                        }
                    }
                    .card()
                    .animation(.spring(duration: 0.3), value: swappingPiece)
                    .animation(.spring(duration: 0.3), value: addingKind)
                }
                .padding(Theme.gutter)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
            // The outfit as it is now, so a swap shows that outfit's picture or the button.
            .modifier(TryOnHost(model: tryOn, inputs: TryOnInputs(outfit: outfit, records: recordsByID)))
            .editorialCanvas()
            .navigationTitle("The outfit")
            .navigationBarTitleDisplayMode(.inline)
            // The pieces follow edits made with the outfit open. One that can be swapped keeps its clothes; a trip
            // day's (a day, and no swaps here) is rebuilt as its card is, and closes when the card has nothing left
            // to show. A saved or worn outfit, or the stylist's, keeps every piece it was.
            .onChange(of: records.map { EditableItem($0.item) }) {
                let closet = Dictionary(records.map { ($0.itemID, $0.item) }) { first, _ in first }
                if swapping != nil {
                    outfit = Self.current(outfit, in: closet)
                } else if context != nil {
                    outfit = Self.asPlanned(outfit, in: closet)
                    if outfit.items.isEmpty {
                        dismiss()
                    }
                } else {
                    outfit = Self.asSaved(outfit, in: closet)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task {
            if tryOn == nil, dependencies.showsTryOn, let renderer = dependencies.tryOn, let consent {
                tryOn = TryOnModel(
                    renderer: renderer,
                    photo: dependencies.bodyPhoto,
                    consent: consent,
                    activity: dependencies.appActivity,
                    isFaceFree: dependencies.tryOnFaceCheck,
                    attempts: dependencies.tryOnAttempts,
                    inFlight: dependencies.tryOnInFlight
                )
            }
        }
        // On the whole screen, not the section: looking at a piece pushes over the section without closing the
        // outfit, and a try-on on its way must survive that. Closed, a try-on that has sent nothing yet is stopped;
        // one already sent goes on to its end (`TryOnModel.close`).
        .onDisappear { tryOn?.close() }
    }

    /// A planned outfit as the closet has its pieces now, the way a trip day's card builds it: a piece filed under
    /// another category since takes its new place (the card rates it there, so the explanation must too), and one
    /// deleted is gone.
    static func asPlanned(_ outfit: Outfit, in closet: [String: Item]) -> Outfit {
        Outfit(items: (outfit.items + outfit.extras).compactMap { closet[$0.id] })
    }

    private func pieceRow(_ item: Item, record: ItemRecord?) -> some View {
        let row = HStack(spacing: 14) {
            ItemThumbnail(item: item, image: record?.cutout, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.role(of: item, in: outfit).uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.inkMuted)
                Text(item.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Text(Self.details(of: item))
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
            Spacer(minLength: 8)
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)

        // The swap button sits beside the link, not inside it, or the link would take its taps.
        return HStack(spacing: 8) {
            if let record {
                NavigationLink { ItemDetailView(record: record) } label: { row }
                    .buttonStyle(.plain)
            } else {
                row
            }
            if swapping?.offersSwap(of: item, in: outfit) == true {
                let isOpen = swappingPiece == item
                Button(isOpen ? "Close" : "Swap") {
                    swappingPiece = isOpen ? nil : item
                }
                .font(.footnote.weight(.semibold))
                .buttonStyle(.pill(.quiet))
                .accessibilityLabel(isOpen ? "Close swaps" : "Swap \(item.name)")
            }
        }
    }

    /// "Add a bag": for each kind of extra the outfit goes without and the closet has one that suits, so an extra
    /// taken off with "Without it" can come back.
    @ViewBuilder
    private func additions(swapping: Swapping, recordsByID: [String: ItemRecord]) -> some View {
        let missing = Finishing.order.filter { kind in !outfit.extras.contains { $0.category == kind } }
        ForEach(missing, id: \.self) { kind in
            let choices = swapping.additions(kind, outfit)
            if !choices.isEmpty {
                let isOpen = addingKind == kind
                HStack {
                    Text(Self.role(of: kind).uppercased())
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.inkMuted)
                    Spacer()
                    Button(isOpen ? "Close" : "Add") { addingKind = isOpen ? nil : kind }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.pill(.quiet))
                        .accessibilityLabel(isOpen ? "Close" : "Add a \(Self.role(of: kind).lowercased())")
                }
                .padding(.vertical, 6)
                if isOpen {
                    options(choices, of: kind, swapping: swapping, recordsByID: recordsByID)
                }
            }
        }
    }

    /// Versions of the outfit to pick from, each shown by its piece of `category` (or "Without it"): the one that
    /// takes the place of `swapped`, when a piece is being swapped and not added.
    @ViewBuilder
    private func options(
        _ options: [ScoredOutfit],
        of category: ItemCategory,
        replacing swapped: Item? = nil,
        swapping: Swapping,
        recordsByID: [String: ItemRecord]
    ) -> some View {
        if options.isEmpty {
            Text("Nothing else in your closet works here today.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
                .padding(.vertical, 8)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    // Options for an extra are the same clothes, so they're told apart by everything worn.
                    ForEach(options, id: \.outfit.compositionID) { option in
                        let replacement = swapped.map { Self.shownPiece(of: option.outfit, replacing: $0, in: outfit) }
                            ?? option.outfit.allItems.first { $0.category == category }
                        Button {
                            swapping.apply(outfit, option)
                            outfit = option.outfit
                            swappingPiece = nil
                            addingKind = nil
                        } label: {
                            VStack(spacing: 6) {
                                if let replacement {
                                    ItemThumbnail(
                                        item: replacement,
                                        image: recordsByID[replacement.id]?.cutout,
                                        size: 84
                                    )
                                } else {
                                    Image(systemName: "minus.circle")
                                        .font(.title)
                                        .foregroundStyle(Theme.inkMuted)
                                        .frame(width: 84, height: 84)
                                        .background(Theme.photoTile, in: .rect(cornerRadius: 17))
                                }
                                Text(replacement?.name ?? "Without it")
                                    .font(.caption)
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                // An extra doesn't change the match, so there's nothing to compare.
                                if category.isCore {
                                    Text(option.matchTitle)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.inkMuted)
                                }
                            }
                            .frame(width: 96)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 8)
            }
        }
    }
}

/// What the screen says of an outfit and its pieces, worked out from them alone.
extension OutfitDetailView {
    /// The piece a swap option is shown by: the one it puts where `swapped` is worn now. Of two tops that is the top
    /// in the same place, over or under; the first top of the option is the shirt that stays, and every option for
    /// the tee was shown as that shirt. Nil when the option goes without the piece ("Without it"), which for one of
    /// two tops means the other is worn alone.
    static func shownPiece(of option: Outfit, replacing swapped: Item, in current: Outfit) -> Item? {
        guard swapped.category == .top, current.innerTop != nil else {
            return option.allItems.first { $0.category == swapped.category }
        }
        guard option.innerTop != nil else { return nil }
        return swapped == current.innerTop ? option.innerTop : option.top
    }

    /// The outfit as the closet has it now: each piece with its tags of today (it can be edited from here, with the
    /// outfit still open), so a swap made afterwards starts from what is true.
    /// - The clothes all stay, since they are what the outfit is: one deleted from the closet, or filed under
    ///   another category since, keeps its place as it was.
    /// - An extra that went to the laundry, was deleted or was filed under another category leaves, so a swap
    ///   doesn't put it back and it never becomes a second hat or one of the clothes.
    /// A saved, worn or suggested outfit with each piece's tags of today (Nadav, 2026-12-17: a piece made oversized
    /// still read "Regular fit" here until the outfit was opened again). The same pieces in the same order: one
    /// deleted, filed under another category since or in the laundry stays as it was.
    static func asSaved(_ outfit: Outfit, in closet: [String: Item]) -> Outfit {
        let asFiled = { (was: Item) in closet[was.id].flatMap { $0.category == was.category ? $0 : nil } ?? was }
        return Outfit(items: (outfit.items + outfit.extras).map(asFiled))
    }

    static func current(_ outfit: Outfit, in closet: [String: Item]) -> Outfit {
        let asFiled = { (was: Item) in closet[was.id].flatMap { $0.category == was.category ? $0 : nil } }
        let clothes = outfit.items.map { asFiled($0) ?? $0 }
        let extras = outfit.extras.compactMap(asFiled).filter(\.isAvailable)
        return Outfit(items: clothes + extras)
    }

    static func role(of item: Item) -> String {
        role(of: item.category)
    }

    /// What a piece is in this outfit, as its row is labeled. Two tops, one over the other, were both a "Top",
    /// which didn't say which goes over which: they are "Worn over" and "Worn under".
    static func role(of item: Item, in outfit: Outfit) -> String {
        guard let under = outfit.innerTop, item.category == .top else { return role(of: item) }
        return item == under ? "Worn under" : "Worn over"
    }

    static func role(of category: ItemCategory) -> String {
        category.role
    }

    /// "Beige and white · Casual · Light · Relaxed fit" for clothes; a bag or belt has no warmth or fit to speak of,
    /// and shoes, a hat or a scarf only warmth. A watch or jewelry is described by its metal ("Silver · Smart
    /// casual"): the colors measured on metal are reflections, so they aren't shown.
    static func details(of item: Item) -> String {
        let colors = item.isJudgedByMetal
            ? item.metal?.title ?? ""
            : item.significantColors.map(\.name).joined(separator: " and ")
        var details = [colors.capitalizingFirstLetter, ScaleLabels.formality(item.formality)]
        if item.category.isCore || item.category == .hat || item.category == .scarf {
            details.append(ScaleLabels.warmth(item.warmth))
        }
        if item.category.hasFit {
            details.append("\(item.fit.title) fit")
        }
        return details.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// How the layers go together, e.g. "Cardigan over the shirt, jacket on top." Nil when there is nothing to say:
    /// a shirt worn open over a tee with nothing on top isn't "No layers needed", and why it works says how the two
    /// are worn.
    static func howToWear(_ outfit: Outfit) -> String? {
        guard let base = outfit.top ?? outfit.onePiece else { return nil }
        let baseName = base.name.lowercased()
        switch (outfit.midLayer, outfit.outerwear) {
        case let (mid?, outer?):
            return "\(mid.name) over the \(baseName), \(outer.name.lowercased()) on top."
        case let (mid?, nil):
            return "\(mid.name) over the \(baseName)."
        case let (nil, outer?):
            return "\(outer.name) over the \(baseName)."
        case (nil, nil):
            return outfit.innerTop == nil ? "No layers needed." : nil
        }
    }
}

#if DEBUG
#Preview {
    let items = PreviewData.items
    OutfitDetailView(outfit: Outfit(items: [items[0], items[2], items[4], items[6]]), occasion: .casual)
        .environment(\.dependencies, .preview())
        .environment(PreviewData.temperatureUnit)
        .modelContainer(PreviewData.container)
}
#endif

/// An outfit opened for detail, as a sheet item.
struct OutfitSelection: Identifiable {
    let outfit: Outfit
    var occasion: Occasion?
    /// The day it was suggested for, when it was (`OutfitDetailView.context`).
    var context: OutfitContext?
    var explainsWeather = true
    /// What keeps a stand-in from the occasion asked for (`OutfitDetailView.shortfall`).
    var shortfall: String?
    var swapping: OutfitDetailView.Swapping?

    var id: String {
        outfit.id
    }
}
