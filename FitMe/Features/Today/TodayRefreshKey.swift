import FitEngine
import Foundation

/// Re-run suggestions whenever an input or the closet changes, or the user corrects what FitMe learned on Your
/// style (removes a pairing, brings an outfit back, forgets everything). Not on reactions or their undo, so the
/// list doesn't jump.
struct TodayRefreshKey: Equatable {
    let occasion: Occasion
    /// Read only on a Sport day: changing it on another day searches for nothing new.
    let workout: Workout?
    /// The slider, the rain and the forecast's range for the day, which a forecast can change on its own: one for a
    /// dry 20° leaves the slider and the rain as they were.
    let weather: Weather
    let palette: Palette
    let feel: TemperatureFeel
    let preferences: StylePreferences
    let correctedAt: Date?
    /// The closet as its owner set it: a piece added, removed or edited (also from an outfit's detail, with this
    /// screen still up) makes the suggestions again. Wearing one doesn't; the list stays put under "Wear this".
    let closet: [Item]

    @MainActor
    init(model: TodayModel, closet: [Item], profile: StyleProfile) {
        occasion = model.occasion
        workout = model.occasion == .sport ? model.workout : nil
        weather = model.context().weather
        palette = model.palette
        feel = profile.temperatureFeel
        preferences = profile.preferences
        correctedAt = profile.correctedAt
        self.closet = closet
    }

    /// `Item ==` is identity, so the pieces are compared by their tags.
    static func == (lhs: TodayRefreshKey, rhs: TodayRefreshKey) -> Bool {
        lhs.occasion == rhs.occasion && lhs.workout == rhs.workout && lhs.weather == rhs.weather
            && lhs.palette == rhs.palette
            && lhs.feel == rhs.feel && lhs.preferences == rhs.preferences
            && lhs.correctedAt == rhs.correctedAt && lhs.closet.count == rhs.closet.count
            && zip(lhs.closet, rhs.closet).allSatisfy { Self.asStyled($0).hasSameTags(as: Self.asStyled($1)) }
    }

    /// The piece without what styles nothing: the colors measured on a watch or jewelry judged by its metal, which
    /// change with a new photo and change no outfit.
    private static func asStyled(_ item: Item) -> Item {
        guard item.isJudgedByMetal else { return item }
        var styled = item
        styled.colors = []
        return styled
    }
}
