import FitEngine
import SwiftUI

/// The guide to occasions, dress codes and styles (`DressCodeGuide`), opened from Today's occasion chips and from
/// the closet's dress-code filter.
struct DressCodeGuideView: View {
    /// Where the guide opens. The filter's Style ⓘ is about styles, which come last, below the fold (ROADMAP: "The
    /// Style ⓘ opens the guide at its top, not at Styles"); every other ⓘ opens at the top.
    enum Start: Identifiable {
        case top, styles

        var id: Self { self }
    }

    var start: Start = .top
    /// The section at the top of the scroll view, as the scroll view reports it.
    @State private var shown: Start?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    content
                }
                .scrollPosition(id: $shown, anchor: .top)
                .task { await openAtStart(proxy) }
            }
            .editorialCanvas()
            .navigationTitle(DressCodeGuide.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(DressCodeGuide.intro)
                .font(.callout)
                .foregroundStyle(Theme.inkMuted)
                .id(Start.top)
            section("Occasions", rows: Occasion.allCases.map { ($0.title, DressCodeGuide.asksFor($0)) })
            section("Dress codes", rows: DressCodeGuide.dressCodes.map {
                (ScaleLabels.formality($0), DressCodeGuide.examples(ofDressCode: $0))
            })
            section(
                "Styles",
                note: DressCodeGuide.stylesIntro,
                rows: StyleTag.allCases.map { ($0.title, $0.meaning) }
            )
            .id(Start.styles)
        }
        // On the stack itself: its sections are what `shown` reports.
        .scrollTargetLayout()
        .padding(Theme.gutter)
    }

    /// In the Simulator, neither a scroll made in `onAppear` nor a starting `scrollPosition` took in the sheet: the
    /// guide opened at its top. So the scroll waits a frame, and once more for the sheet to finish sliding up if it
    /// still didn't land (`shown` is what the scroll view reports at its top).
    private func openAtStart(_ proxy: ScrollViewProxy) async {
        guard start == .styles else { return }
        await Task.yield()
        proxy.scrollTo(Start.styles, anchor: .top)
        // Cancelled when the sheet closes first: nothing left to scroll.
        guard await (try? Task.sleep(for: Self.sheetPresentation)) != nil else { return }
        if shown != .styles {
            proxy.scrollTo(Start.styles, anchor: .top)
        }
    }

    /// About as long as a sheet takes to slide up.
    private static let sheetPresentation = Duration.milliseconds(400)

    private func section(
        _ title: String,
        note: String? = nil,
        rows: [(name: String, detail: String)]
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(text: title)
                .padding(.bottom, 4)
            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 4)
            }
            ForEach(rows, id: \.name) { row in
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(row.detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                Divider().overlay(Theme.line)
            }
        }
    }
}

#if DEBUG
#Preview {
    DressCodeGuideView()
}

#Preview("At styles") {
    DressCodeGuideView(start: .styles)
}
#endif
