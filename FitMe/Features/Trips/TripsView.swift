import os
import SwiftData
import SwiftUI

/// Every trip: on the road now, coming up, and past.
struct TripsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppNavigation.self) private var navigation
    @Query(sort: \TripRecord.startDate) private var trips: [TripRecord]
    @Query private var closet: [ItemRecord]
    @State private var isPlanning = false
    @State private var path: [UUID] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if trips.isEmpty {
                        emptyState
                    } else {
                        section("On the road", trips.filter { $0.details.phase() == .ongoing })
                        section("Coming up", trips.filter { $0.details.phase() == .upcoming })
                        section("Past trips", trips.filter { $0.details.phase() == .finished }.reversed())
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 80)
            }
            .tabTitle("Trips")
            .editorialCanvas()
            .toolbar {
                // With no clothes the wizard would end at a disabled "Pack my bag"; existing trips stay open.
                if !trips.isEmpty, closet.contains(where: \.category.isCore) {
                    Button("Plan a trip", systemImage: "plus") { isPlanning = true }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let trip = trips.first(where: { $0.tripID == id }) {
                    TripDetailView(trip: trip)
                }
            }
            .sheet(isPresented: $isPlanning) {
                TripWizardView(editing: nil) { path = [$0.tripID] }
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "suitcase.rolling")
                .font(.largeTitle)
                .foregroundStyle(Theme.terracotta)
            Text("Pack less, wear everything")
                .font(Theme.title(24))
                .foregroundStyle(Theme.ink)
            Text(
                "Tell FitMe where you're going and what each day holds. It picks the fewest pieces from your "
                    + "closet that dress every day, and plans the outfits."
            )
            .font(.callout)
            .foregroundStyle(Theme.inkMuted)
            if !closet.contains(where: \.category.isCore) {
                // Said here, not at the end of the wizard, where it used to be found out after planning every day.
                Text("A bag is packed from your closet, so add your clothes first.")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 10) {
                    Button("Take photos") { navigation.addClothes(.camera) }
                        .buttonStyle(.pill(.accent))
                    Button("Choose from library") { navigation.addClothes(.library) }
                        .buttonStyle(.pill(.quiet))
                }
                .padding(.top, 4)
            } else {
                Button("Plan a trip") { isPlanning = true }
                    .buttonStyle(.pill(.accent))
                    .padding(.top, 4)
            }
        }
        .card(padding: 22)
    }

    @ViewBuilder
    private func section(_ title: String, _ trips: some Collection<TripRecord>) -> some View {
        if !trips.isEmpty {
            SectionTitle(text: title)
            ForEach(Array(trips)) { trip in
                NavigationLink(value: trip.tripID) {
                    TripRow(details: trip.details)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Delete trip", systemImage: "trash", role: .destructive) { delete(trip) }
                }
            }
        }
    }

    private func delete(_ trip: TripRecord) {
        modelContext.delete(trip)
        do {
            try modelContext.save()
        } catch {
            Logger.trips.error("Couldn't delete the trip: \(String(describing: error))")
        }
    }
}

private struct TripRow: View {
    let details: TripDetails

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: details.phase() == .ongoing ? "airplane" : "suitcase")
                .font(.title3)
                .foregroundStyle(Theme.sageInk)
                .frame(width: 46, height: 46)
                .background(Theme.sage, in: .circle)
            VStack(alignment: .leading, spacing: 4) {
                Text(details.name)
                    .font(Theme.title(19))
                    .foregroundStyle(Theme.ink)
                Text("\(details.dateRange) · \(details.dayCountText)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
                HStack(spacing: 6) {
                    Badge(text: details.bagSummary(separator: " · "))
                    if details.phase() == .finished, details.debrief == nil {
                        Badge(text: "How did it go?", tint: (Theme.butter, Theme.butterInk))
                    }
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkMuted)
                .padding(.top, 14)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview {
    TripsView()
        .environment(\.dependencies, .preview())
        .environment(PreviewData.temperatureUnit)
        .modelContainer(PreviewData.container)
}
#endif
