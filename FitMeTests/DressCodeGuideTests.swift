import FitEngine
import Testing
@testable import FitMe

struct DressCodeGuideTests {
    /// "Lounge" in the closet's filter, next to Today's occasions without one, read as a missing occasion; and a
    /// running half-zip shown as Lounge puzzled Nadav. The lowest dress code is gym clothes as much as lounge wear.
    @Test func theLowestDressCodeIsGymAndLounge() {
        #expect(ScaleLabels.formality(1) == "Gym & lounge")
        #expect((2 ... 5).map(ScaleLabels.formality) == ["Casual", "Smart casual", "Dressy", "Black tie"])
    }

    /// The stylist reads the same label, so its prompts say it too.
    @Test func theStylistIsToldTheSameLabel() {
        let tracker = Item(
            id: "r", name: "Running half-zip", category: .midLayer, colors: [ItemColor(hex: "#1A1A1A")],
            formality: 1, warmth: 2, styleTags: [.sporty]
        )
        let line = ClaudeStylist.describe(tracker)
        #expect(line.contains("gym & lounge dress code"), "\(line)")
    }

    /// Every chip on Today has its own line: none left blank, and no two the same.
    @Test func everyOccasionSaysWhatItAsksFor() {
        let lines = Occasion.allCases.map(DressCodeGuide.asksFor)
        #expect(lines.allSatisfy { !$0.isEmpty })
        #expect(Set(lines).count == Occasion.allCases.count)
    }

    /// The look-alikes say what sets them apart.
    @Test func lookAlikeOccasionsSayWhatSetsThemApart() {
        #expect(DressCodeGuide.asksFor(.work).contains("Business casual"))
        #expect(DressCodeGuide.asksFor(.date).contains("a little dressier"))
        #expect(DressCodeGuide.asksFor(.sport).contains("workout pieces only"))
        #expect(DressCodeGuide.asksFor(.hike).contains("outdoor or workout pieces"))
        // What the lines promise, as the engine has it.
        #expect(Occasion.date.targetFormality > Occasion.smartCasual.targetFormality)
        #expect(Occasion.sport.requiredStyles == [.sporty])
        #expect(Occasion.hike.requiredStyles == [.outdoor, .sporty])
    }

    @Test func everyDressCodeHasExamples() {
        let examples = DressCodeGuide.dressCodes.map(DressCodeGuide.examples(ofDressCode:))
        #expect(DressCodeGuide.dressCodes == 1 ... 5)
        #expect(examples.allSatisfy { !$0.isEmpty })
        #expect(Set(examples).count == 5)
        #expect(DressCodeGuide.examples(ofDressCode: 3).contains("plain button-up"))
    }

    @Test func everyStyleSaysWhatItMeans() {
        let meanings = StyleTag.allCases.map(\.meaning)
        #expect(meanings.allSatisfy { !$0.isEmpty })
        #expect(Set(meanings).count == StyleTag.allCases.count)
    }

    /// The Styles part opens by saying how a style differs from a dress code, and no occasion still says sporty.
    @Test func theGuideSaysHowAStyleDiffersFromADressCode() {
        #expect(DressCodeGuide.stylesIntro == "A dress code says how dressed-up a piece is; a style says what kind "
            + "of piece it is. Workout pieces are usually Gym & lounge, but a hoodie or sweats can be Gym & lounge "
            + "without being made for a workout.")
        #expect(DressCodeGuide.stylesIntro.contains(ScaleLabels.formality(1)))
        #expect(DressCodeGuide.stylesIntro.contains(StyleTag.sporty.title))
        #expect(Occasion.allCases.map(DressCodeGuide.asksFor).allSatisfy { !$0.lowercased().contains("sporty") })
    }

    /// The filter's Style ⓘ opened the guide at its top, above the occasions and dress codes; it opens at Styles.
    /// Every other ⓘ (Today's, the dress code's) opens at the top. Whether the scroll lands is checked on screen.
    @MainActor
    @Test func theGuideOpensAtTheTopUnlessAskedForStyles() {
        #expect(DressCodeGuideView().start == .top)
        #expect(DressCodeGuideView(start: .styles).start == .styles)
    }
}
