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
        #expect(DressCodeGuide.asksFor(.sport).contains("sporty pieces only"))
        #expect(DressCodeGuide.asksFor(.hike).contains("outdoor or sporty pieces"))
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
}
