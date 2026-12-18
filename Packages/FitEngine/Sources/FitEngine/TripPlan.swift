import Foundation

/// A trip broken into outfit slots, grouped so slots with the same needs can share outfits.
struct TripPlan {
    /// Slots that share an occasion and weather band.
    struct Group {
        let context: OutfitContext
        /// Set on rainy days when the items to pack from include a water-resistant jacket.
        var needsRainJacket = false
        /// Set on cold rainy days when the items include water-resistant shoes. Not for formal events: dress shoes
        /// are leather-soled, and nobody expects boots with black tie.
        var needsDryShoes = false

        func accepts(_ outfit: Outfit) -> Bool {
            (!needsRainJacket || outfit.outerwear?.waterResistant == true)
                && (!needsDryShoes || outfit.shoes?.waterResistant == true)
        }
    }

    struct Slot {
        let dayIndex: Int
        let occasion: Occasion
        let group: Int
    }

    private(set) var groups: [Group]
    let slots: [Slot]
    /// Slot indices per laundry cycle. A top or one-piece is worn at most once per cycle.
    let cycles: [[Int]]

    init(trip: [TripDay], laundryEveryNDays: Int?, profile: StyleProfile?) {
        var groupIndex: [String: Int] = [:]
        var groupOccasions: [Occasion] = []
        var groupDays: [[TripDay]] = []
        var slots: [Slot] = []

        for (dayIndex, day) in trip.enumerated() {
            for occasion in day.occasions {
                // The band the person is dressed for: their temperature setting (and a workout) shift it.
                let felt = OutfitContext(occasion: occasion, weather: day.weather, profile: profile).dressingWeather
                let key = "\(occasion.rawValue)@\(felt.bandKey)"
                let group = groupIndex[key] ?? groupDays.count
                if group == groupDays.count {
                    groupIndex[key] = group
                    groupOccasions.append(occasion)
                    groupDays.append([])
                }
                groupDays[group].append(day)
                slots.append(Slot(dayIndex: dayIndex, occasion: occasion, group: group))
            }
        }

        // Each group dresses for its harshest day, and is never empty by construction.
        groups = zip(groupOccasions, groupDays).map { occasion, days in
            let weather = days.dropFirst().reduce(days[0].weather) { $0.harsher(with: $1.weather) }
            return Group(context: OutfitContext(
                occasion: occasion,
                weather: weather,
                date: days[0].date,
                profile: profile
            ))
        }
        self.slots = slots

        let cycleLength = laundryEveryNDays ?? max(trip.count, 1)
        cycles = Dictionary(grouping: slots.indices) { slots[$0].dayIndex / cycleLength }
            .sorted { $0.key < $1.key }
            .map(\.value)
    }

    /// The same plan, asking rainy days for rain gear that `items` include: a trip in cold rain should come with a
    /// jacket that keeps water out and shoes that keep feet dry, when the closet has them.
    func requiringRainGear(from items: [Item]) -> TripPlan {
        var copy = self
        copy.groups = groups.map { group in
            let weather = group.context.dressingWeather
            let has = { (category: ItemCategory) in
                items
                    .contains {
                        $0.category == category && $0.waterResistant && Rules.isEligible($0, for: group.context)
                    }
            }
            var result = group
            result.needsRainJacket = weather.isRainy && has(.outerwear)
            // A rainy hike at 13° still wants boots that keep water out (`feetWeather`).
            result.needsDryShoes = weather.isRainy && group.context.feetWeather.feelsLikeC < 15 && group.context
                .occasion != .formal
                && has(.shoes)
            return result
        }
        return copy
    }
}
