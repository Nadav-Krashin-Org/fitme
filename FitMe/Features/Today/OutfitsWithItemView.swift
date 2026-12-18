import FitEngine
import SwiftUI

/// Outfits built around one closet item, opened from its detail screen.
struct OutfitsWithItemView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(TemperatureUnitModel.self) private var temperatureUnit
    let item: Item
    @State private var model: TodayModel?

    var body: some View {
        Group {
            if let model {
                OutfitPlanner(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("With \(item.name.inSentence)")
        .navigationBarTitleDisplayMode(.inline)
        .editorialCanvas()
        .task {
            if model == nil {
                model = dependencies.makeTodayModel(anchor: item, units: temperatureUnit)
            }
        }
    }
}
