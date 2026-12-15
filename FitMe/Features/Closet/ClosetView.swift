import FitEngine
import os
import PhotosUI
import SwiftData
import SwiftUI

struct ClosetView: View {
    @Environment(CaptureModel.self) private var capture
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dependencies) private var dependencies
    @Query(sort: \ItemRecord.name) private var records: [ItemRecord]
    @Query private var drafts: [CaptureDraft]
    @State private var pickerSelection: [PhotosPickerItem] = []
    @State private var isShowingInbox = false
    @State private var isPickingPhotos = false
    @State private var isShowingCamera = false
    @State private var isCheckingBeforeBuying = false
    /// Shots from the camera, imported once its screen has closed so the inbox can open.
    @State private var cameraShots: [@Sendable () async -> Data?] = []
    @State private var filter = ClosetFilter()
    @State private var isShowingFilters = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 14, alignment: .top)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if !drafts.isEmpty || capture.importing > 0 {
                        inboxBanner
                    }
                    if records.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "hanger")
                                .font(.title)
                                .foregroundStyle(Theme.terracotta)
                            Text("Start your closet")
                                .font(Theme.title(20))
                                .foregroundStyle(Theme.ink)
                            Text(emptyHint)
                                .font(.callout)
                                .foregroundStyle(Theme.inkMuted)
                            HStack(spacing: 10) {
                                Button("Take photos") { isShowingCamera = true }
                                    .buttonStyle(.pill(.accent))
                                Button("Choose from library") { isPickingPhotos = true }
                                    .buttonStyle(.pill(.quiet))
                            }
                            .padding(.top, 4)
                        }
                        .card(padding: 22)
                    } else {
                        insightsLink
                        categoryChips
                        if sections.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Nothing in the closet matches these filters.")
                                    .font(.callout)
                                    .foregroundStyle(Theme.inkMuted)
                                Button("Clear filters") {
                                    filter = ClosetFilter()
                                }
                                .buttonStyle(.pill(.quiet))
                            }
                            .card()
                        }
                        ForEach(sections, id: \.category) { section in
                            categorySection(section.category, records: section.records)
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 40)
            }
            .navigationTitle("Closet")
            .editorialCanvas()
            .navigationDestination(for: String.self) { id in
                if let record = records.first(where: { $0.itemID == id }) {
                    ItemDetailView(record: record)
                }
            }
            .navigationDestination(for: ClosetRoute.self) { route in
                switch route {
                case .insights: InsightsView()
                }
            }
            .searchable(text: $filter.search, prompt: "Search items or brands")
            .sheet(isPresented: $isShowingFilters) {
                ClosetFilterSheet(
                    filter: $filter,
                    options: ClosetFilter.Options(records.map { ($0.item, $0.brand) }, keeping: filter),
                    matchingCount: visibleRecords.count
                )
                .presentationDetents([.medium, .large])
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Take photos", systemImage: "camera") { isShowingCamera = true }
                        Button("Choose from library", systemImage: "photo.on.rectangle") { isPickingPhotos = true }
                        Button("Check before you buy", systemImage: "storefront") { isCheckingBeforeBuying = true }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Theme.onTerracotta)
                            .frame(width: 34, height: 34)
                            .background(Theme.terracotta, in: .circle)
                    }
                    .accessibilityLabel("Add clothes")
                }
            }
            .photosPicker(isPresented: $isPickingPhotos, selection: $pickerSelection, matching: .images)
            .fullScreenCover(isPresented: $isShowingCamera, onDismiss: importCameraShots) {
                BatchCameraView(camera: dependencies.camera) { cameraShots = $0 }
            }
            .onChange(of: pickerSelection) { _, selection in
                guard !selection.isEmpty else { return }
                pickerSelection = []
                isShowingInbox = true
                Task { await capture.importPhotos(selection.map(Self.loader)) }
            }
            .sheet(isPresented: $isShowingInbox) { InboxView() }
            .sheet(isPresented: $isCheckingBeforeBuying) { StoreCheckView() }
            .onAppear(perform: openRequestedSource)
            .onChange(of: navigation.addRequest) { openRequestedSource() }
        }
    }

    // MARK: Sections

    private var inboxBanner: some View {
        let processing = drafts.count(where: { $0.status == .processing })
        let toReview = drafts.count - processing
        let summary = [
            capture.importing > 0 ? "importing \(capture.importing)" : nil,
            toReview > 0 ? "\(toReview) to review" : nil,
            processing > 0 ? "\(processing) processing" : nil,
        ].compactMap(\.self).joined(separator: " · ")
        return Button { isShowingInbox = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "tray.full")
                    .font(.title3)
                    .foregroundStyle(Theme.onTerracotta)
                    .frame(width: 44, height: 44)
                    .background(Theme.terracotta, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Inbox").font(Theme.title(17)).foregroundStyle(Theme.ink)
                    Text(summary).font(.footnote).foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.inkMuted)
                    .accessibilityHidden(true)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private var insightsLink: some View {
        NavigationLink(value: ClosetRoute.insights) {
            HStack(spacing: 14) {
                Image(systemName: "lightbulb")
                    .font(.title3)
                    .foregroundStyle(Theme.sageInk)
                    .frame(width: 44, height: 44)
                    .background(Theme.sage, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Insights").font(Theme.title(17)).foregroundStyle(Theme.ink)
                    Text("What your closet can do, and what it's missing")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.inkMuted)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }

    private var categoryChips: some View {
        let present = Set(records.map(\.category))
        let categories = ItemCategory.allCases.filter(present.contains)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton(
                    title: filter.refinementCount == 0 ? "Filters" : "Filters · \(filter.refinementCount)",
                    isOn: filter.refinementCount > 0,
                    tint: (Theme.sage, Theme.sageInk)
                ) {
                    isShowingFilters = true
                }
                .accessibilityHint("Color, dress code and brand")
                ChipButton(title: "All", isOn: filter.category == nil) { filter.category = nil }
                ForEach(categories, id: \.self) { category in
                    ChipButton(title: category.title, isOn: filter.category == category) { filter.category = category }
                }
            }
            .padding(.horizontal, Theme.gutter)
        }
        .padding(.horizontal, -Theme.gutter)
    }

    private var visibleRecords: [ItemRecord] {
        records.filter { filter.matches($0.item, brand: $0.brand) }
    }

    private var sections: [(category: ItemCategory, records: [ItemRecord])] {
        Dictionary(grouping: visibleRecords, by: \.category)
            .sorted { $0.key.layerOrder < $1.key.layerOrder }
            .map { ($0.key, $0.value) }
    }

    /// Onboarding and Today's empty state ask for the camera or the library from another tab.
    private func openRequestedSource() {
        switch navigation.addRequest {
        case .camera: isShowingCamera = true
        case .library: isPickingPhotos = true
        case nil: return
        }
        navigation.addRequest = nil
    }

    private var emptyHint: String {
        switch AppEnvironment.current {
        case .staging:
            "Photograph your clothes or choose photos, or load the demo closet from Settings. \(InboxView.photoTip)"
        case .production: "Photograph your clothes one after another, or choose photos. \(InboxView.photoTip)"
        }
    }

    private func categorySection(_ category: ItemCategory, records: [ItemRecord]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(text: category.title)
                Text("\(records.count)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
            if category == .top {
                ForEach(TopsBySleeve.groups(of: records) { $0.item.sleeve }, id: \.group) { group in
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.group.title)
                            .font(Theme.title(17))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityAddTraits(.isHeader)
                        Text("\(group.tops.count)")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkMuted)
                    }
                    .padding(.top, 4)
                    grid(of: group.tops)
                }
            } else {
                grid(of: records)
            }
        }
    }

    private func grid(of records: [ItemRecord]) -> some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
            ForEach(records) { record in
                NavigationLink(value: record.itemID) {
                    VStack(alignment: .leading, spacing: 6) {
                        ItemThumbnail(
                            item: record.item,
                            image: record.cutout,
                            size: 96,
                            isFramed: record.cutout == nil
                        )
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Theme.photoTile, in: .rect(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.shadow, radius: 8, y: 3)
                        Text(record.name)
                            .font(.caption)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func importCameraShots() {
        guard !cameraShots.isEmpty else { return }
        let shots = cameraShots
        cameraShots = []
        isShowingInbox = true
        Task { await capture.importPhotos(shots) }
    }

    private static func loader(for item: PhotosPickerItem) -> @Sendable () async -> Data? {
        {
            do {
                return try await item.loadTransferable(type: Data.self)
            } catch {
                Logger.capture.error("Couldn't load a picked photo: \(String(describing: error))")
                return nil
            }
        }
    }
}

#if DEBUG
#Preview {
    ClosetView()
        .environment(\.dependencies, .preview())
        .environment(PreviewData.captureModel)
        .environment(AppNavigation())
        .environment(PreviewData.temperatureUnit)
        .modelContainer(PreviewData.container)
}
#endif

/// Screens pushed in the Closet tab besides item details (which are pushed by item id). Links must push values, not
/// views: an item pushed by value from a view pushed by destination pops that view instead.
enum ClosetRoute: Hashable {
    case insights
}
