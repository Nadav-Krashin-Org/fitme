import FitEngine
import SwiftUI

/// The guide to occasions, dress codes and styles (`DressCodeGuide`), opened from Today's occasion chips and from
/// the closet's dress-code filter.
struct DressCodeGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(DressCodeGuide.intro)
                        .font(.callout)
                        .foregroundStyle(Theme.inkMuted)
                    section("Occasions", rows: Occasion.allCases.map { ($0.title, DressCodeGuide.asksFor($0)) })
                    section("Dress codes", rows: DressCodeGuide.dressCodes.map {
                        (ScaleLabels.formality($0), DressCodeGuide.examples(ofDressCode: $0))
                    })
                    section(
                        "Styles",
                        note: DressCodeGuide.stylesIntro,
                        rows: StyleTag.allCases.map { ($0.title, $0.meaning) }
                    )
                }
                .padding(Theme.gutter)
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
#endif
