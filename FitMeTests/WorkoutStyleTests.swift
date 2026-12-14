import FitEngine
import Foundation
import Testing
@testable import FitMe

/// Nadav read the style "Sporty" and the dress code "Gym & lounge" as the same thing. Since 2026-12-14 the tagger
/// gives the style only to pieces made for exercise, so it's shown, and told to the stylist, as Workout. The stored
/// tag stays "sporty", so no piece's tags change.
struct WorkoutStyleTests {
    private let shorts = Item(
        id: "g", name: "Gym shorts", category: .bottom, colors: [ItemColor(hex: "#1A1A1A")],
        formality: 1, warmth: 1, styleTags: [.sporty, .minimal]
    )

    @Test func theSportyStyleIsShownAsWorkout() {
        #expect(StyleTag.sporty.title == "Workout")
        #expect(StyleTag.sporty.meaning == "Made for running, the gym or training")
        #expect(StyleTag.sporty.rawValue == "sporty")
        #expect(StyleTag.minimal.title == "Minimal", "the others keep their names")
    }

    @Test func screensNameTheWorkoutStyle() {
        #expect(StylePreferencesEditor.stylesLine([.sporty, .classic]) == "Classic, Workout")
        #expect(OutfitExplanation.clause(for: .sharedStyle(.sporty), unit: .celsius) == "All workout pieces")
    }

    /// The stylist is told the name Nadav sees, so it says "workout" to him too.
    @Test func theStylistIsToldTheWorkoutStyle() {
        let line = ClaudeStylist.describe(shorts)
        #expect(line.contains("minimal, workout style"), "\(line)")
        #expect(!line.contains("sporty"), "\(line)")
    }

    /// The chat is told the same, in the taste stated and in the closet's lines.
    @Test func theChatIsToldTheWorkoutStyle() {
        let brief = ChatBrief(
            closet: [shorts], preferences: StylePreferences(styles: [.classic, .sporty]), temperatureFeel: .average,
            temperatureUnit: .celsius, weather: nil, today: Date(timeIntervalSinceReferenceDate: 0)
        )
        let system = ClaudeStylistChat.system(brief: brief, closet: NumberedCloset(brief.closet))
        #expect(system.contains("The user's taste: leans classic, workout in style."), "\(system)")
        #expect(system.contains("minimal, workout style"), "\(system)")
        #expect(!system.contains("sporty"), "\(system)")
    }
}
