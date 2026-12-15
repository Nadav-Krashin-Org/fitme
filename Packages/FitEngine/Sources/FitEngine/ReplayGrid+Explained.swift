import Foundation

public extension ReplayGrid.Result {
    /// The findings that are the engine going wrong: every one but a day an outfit can't be had for a reason that is
    /// no mistake. That is a day of an occasion the closet lacks what it takes for (`occasionGaps`: a run in a
    /// closet with no sportswear, a formal event with no dress shoes), or "Outfits with this" for a piece that isn't
    /// worn on the day (a formal blazer on a casual one). A closet that can't make any outfit at all, with no shoes
    /// say (`Rules.missingBasics`), lacks something for every occasion, and is broken data rather than a reason:
    /// its days stay findings. `closet` is what the grid ran on. The engine's tests and `make test-replay` both fail
    /// on any finding this returns, so the two share one rule.
    ///
    /// The closest outfits offered in place of an occasion's (`ScoredOutfit.standIn`) are explained the same way, by
    /// what the closet lacks for it, around a piece or not. What is wrong with them otherwise, a broken rule or too
    /// cold, is a finding of its own, as on any day.
    func unexplainedFindings(in closet: [Item]) -> [ReplayGrid.Finding] {
        let lacksForTheOccasion = { (day: ReplayGrid.Day) in
            occasionGaps[day.occasion] != nil && Rules.missingBasics(in: closet).isEmpty
        }
        return findings.filter { finding in
            let day = finding.day
            guard finding.kind != .closestOutfits else { return !lacksForTheOccasion(day) }
            guard finding.kind == .noOutfit, let context = days.first(where: { $0.day == day })?.context else {
                return true
            }
            let explained = if let piece = day.piece {
                !Rules.isEligible(piece, for: context)
            } else {
                lacksForTheOccasion(day)
            }
            return !explained
        }
    }
}
