import FitEngine
import SwiftUI

/// A run is dressed for warmer than the gym, so a Sport day asks which.
struct WorkoutChips: View {
    @Binding var workout: Workout

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Workout.allCases, id: \.self) { kind in
                ChipButton(title: kind.title, isOn: workout == kind, tint: Theme.tint(for: .sport)) {
                    workout = kind
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Kind of workout")
    }
}

#if DEBUG
#Preview {
    @Previewable @State var workout = Workout.run
    WorkoutChips(workout: $workout)
        .padding()
        .background(Theme.canvas)
}
#endif
