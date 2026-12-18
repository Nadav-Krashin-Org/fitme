import FitEngine
import SwiftData
import SwiftUI

/// Every piece of clothing with its fit, one tap each: the fast way to say how a closet is cut, since "Regular" is
/// also what a piece is tagged when nobody looked. The taps are kept in `PieceFits` and saved together when the
/// screen is left or the app goes to the background.
struct PieceFitsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query private var records: [ItemRecord]
    let edits: PieceFits

    var body: some View {
        let recordsByID = Dictionary(records.map { ($0.itemID, $0) }) { first, _ in first }
        let rows = edits.order.compactMap { recordsByID[$0] }
        let regular = rows.count { edits.fit(of: $0) == .regular }

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text(
                    "Tap how each piece is cut. \(regular) of \(rows.count) say Regular, which is also what a "
                        + "piece gets when nobody looked. Saved when you leave."
                )
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
                if edits.saveFailed {
                    Label(
                        "Couldn't save your last changes. They're kept here; leave this screen to try again.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .font(.footnote)
                    .foregroundStyle(Theme.terracotta)
                }
                ForEach(rows, id: \.itemID) { record in
                    row(record)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 80)
        }
        .navigationTitle("Fit of your pieces")
        .navigationBarTitleDisplayMode(.inline)
        .editorialCanvas()
        .onAppear { edits.open(with: records.map(\.item)) }
        // Also when the closet changes behind this screen: a piece added in the Closet tab joins the list.
        .task(id: records.filter(\.category.hasFit).map(\.itemID).sorted()) {
            edits.reconcile(with: records.map(\.item))
        }
        .onDisappear { edits.commit(to: records, in: modelContext) }
        // The background only: a glance at Control Center isn't leaving.
        .onChange(of: scenePhase) {
            if scenePhase == .background {
                edits.commit(to: records, in: modelContext)
            }
        }
    }

    /// The buttons get the card's whole width: beside the photo, "Oversized" doesn't fit.
    private func row(_ record: ItemRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ItemThumbnail(item: record.item, image: record.cutout, size: 48)
                Text(record.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            Picker("Fit of \(record.name.inSentence)", selection: Binding(
                get: { edits.fit(of: record) },
                set: { edits.choose($0, for: record) }
            )) {
                ForEach(Fit.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .card()
    }
}

#if DEBUG
#Preview {
    NavigationStack { PieceFitsView(edits: PieceFits()) }
        .environment(\.dependencies, .preview())
        .modelContainer(PreviewData.container)
}
#endif
