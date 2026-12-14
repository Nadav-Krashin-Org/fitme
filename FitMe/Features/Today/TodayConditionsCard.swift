import FitEngine
import SwiftUI

/// Today's controls: the temperature to dress for (with what the user's own setting makes of it), rain, and the color
/// mood. One line until "Change" is tapped, so the first outfit isn't pushed off the screen by settings most days
/// don't need.
struct TodayConditionsCard: View {
    @Bindable var model: TodayModel
    let feel: TemperatureFeel
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.summary(
                    feelsLikeC: model.feelsLikeC,
                    isRainy: model.isRainy,
                    palette: model.palette,
                    unit: model.units.unit
                ))
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Button(isOpen ? "Done" : "Change") {
                    withAnimation(.easeInOut(duration: 0.2)) { isOpen.toggle() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.terracotta)
                .accessibilityLabel(isOpen ? "Done changing" : "Change temperature, rain and colors")
            }
            // On a line of its own under the summary: beside "Change" it would leave the summary a narrow column. Above
            // the controls when they're open, so it's in the same place either way.
            if model.isOffForecast {
                Button("Use today's weather", systemImage: "arrow.uturn.backward") {
                    withAnimation(.easeInOut(duration: 0.2)) { model.resetToForecast() }
                }
                .buttonStyle(.pill(.quiet))
                .accessibilityLabel("Set temperature and rain back to today's forecast")
            }
            if isOpen {
                controls
            }
        }
        .card()
    }

    /// "Dressing for 18° · rain · mixed colors".
    static func summary(feelsLikeC: Double, isRainy: Bool, palette: Palette, unit: TemperatureUnit) -> String {
        "Dressing for \(unit.format(feelsLikeC))" + (isRainy ? " · rain" : "")
            + " · \(palette.title.lowercased()) colors"
    }

    /// What VoiceOver says for the slider, which holds Celsius whatever is shown: "64 degrees Fahrenheit".
    static func spokenTemperature(feelsLikeC: Double, unit: TemperatureUnit) -> String {
        "\(unit.degrees(feelsLikeC)) degrees \(unit.name)"
    }

    /// The slider's value in the shown scale, so in Fahrenheit it moves one °F at a time (in Celsius steps, 68, 70,
    /// 72, 73: 69 and 71 couldn't be set). The model keeps the exact Celsius; every display rounds it back to the °F
    /// picked.
    static func shownTemperature(of model: TodayModel, in unit: TemperatureUnit) -> Binding<Double> {
        Binding(
            get: { unit.value(model.feelsLikeC) },
            set: { model.feelsLikeC = unit.celsius(forShown: $0) }
        )
    }

    @ViewBuilder
    private var controls: some View {
        let unit = model.units.unit
        HStack(alignment: .firstTextBaseline) {
            Text("Feels like")
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
            Text(unit.format(model.feelsLikeC))
                .font(Theme.title(28))
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
            Spacer()
            Toggle(isOn: $model.isRainy) {
                Label("Rain", systemImage: "cloud.rain")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkMuted)
            }
            .fixedSize()
            .tint(Theme.terracotta)
        }
        Slider(value: Self.shownTemperature(of: model, in: unit), in: unit.range(TodayModel.temperatureRange), step: 1)
            .tint(Theme.terracotta)
            .accessibilityLabel("Feels-like temperature")
            .accessibilityValue(Self.spokenTemperature(feelsLikeC: model.feelsLikeC, unit: unit))
        if let note = TodayModel.feelNote(feelsLikeC: model.feelsLikeC, feel: feel, unit: unit) {
            Label(note, systemImage: feel.symbol)
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
        HStack(spacing: 8) {
            Text("Color")
                .font(.subheadline)
                .foregroundStyle(Theme.inkMuted)
            Spacer()
            ForEach(Palette.allCases, id: \.self) { palette in
                ChipButton(title: palette.title, isOn: model.palette == palette) {
                    model.palette = palette
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Color mood")
    }
}
