import Foundation

public extension ScoredOutfit {
    /// Why it was swapped in anyway, as its card says it: its clothes' reason, then each extra's in the order extras
    /// are chosen (`Finishing.order`), each said once.
    var forcedReasons: [SwapReason] {
        Self.forcedReasons(of: outfit, clothes: forcedFor, extras: forcedExtras)
    }

    /// `outfit`'s reasons for being swapped in anyway, from its clothes' (`forcedFor`) and its extras'
    /// (`forcedExtras`), as `forcedReasons` says them: for a screen that holds them apart from a scored outfit.
    static func forcedReasons(of outfit: Outfit, clothes: SwapReason?, extras: [String: SwapReason]) -> [SwapReason] {
        let worn = Finishing.order.compactMap { kind in outfit.extras.first { $0.category == kind } }
        var reasons: [SwapReason] = []
        for reason in [clothes] + worn.map({ extras[$0.id] }) {
            if let reason, !reasons.contains(reason) {
                reasons.append(reason)
            }
        }
        return reasons
    }

    /// This card wearing `version`'s extras, a version of it with only its extras changed: its score, marks and the
    /// clothes' reason stay; the extras it keeps keep theirs, and the ones `version` brings in bring theirs (none
    /// when offered).
    func wearingExtras(of version: ScoredOutfit) -> ScoredOutfit {
        ScoredOutfit(
            outfit: version.outfit,
            breakdown: breakdown,
            coldCause: coldCause,
            standIn: standIn,
            forcedFor: forcedFor,
            forcedExtras: Self.forcedExtras(keeping: forcedExtras, wearing: version)
        )
    }

    /// The extras' reasons once `version` is worn in place of an outfit whose extras had `kept`: those of the extras
    /// still worn, and those `version` brings in.
    static func forcedExtras(
        keeping kept: [String: SwapReason],
        wearing version: ScoredOutfit
    ) -> [String: SwapReason] {
        let worn = Set(version.outfit.extras.map(\.id))
        return kept.filter { worn.contains($0.key) }.merging(version.forcedExtras) { _, brought in brought }
    }

    /// The same outfit with `extra` swapped in from "Not for today", for `reason`. The clothes and their marks stay:
    /// an extra changes none of them.
    internal func forcing(_ extra: Item, for reason: SwapReason) -> ScoredOutfit {
        ScoredOutfit(
            outfit: outfit,
            breakdown: breakdown,
            coldCause: coldCause,
            standIn: standIn,
            forcedFor: forcedFor,
            forcedExtras: forcedExtras.merging([extra.id: reason]) { _, new in new }
        )
    }
}
