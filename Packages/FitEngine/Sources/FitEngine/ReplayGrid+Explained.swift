import Foundation

public extension ReplayGrid.Result {
    /// The findings that are the engine going wrong: every one but a day an outfit can't be had for a reason that is
    /// no mistake. That is a run or a hike in a closet with no sportswear or outdoor gear, or "Outfits with this" for
    /// a piece that isn't worn on the day (a formal blazer on a casual one). `closet` is what the grid ran on. The
    /// engine's tests and `make test-replay` both fail on any finding this returns, so the two share one rule.
    func unexplainedFindings(in closet: [Item]) -> [ReplayGrid.Finding] {
        findings.filter { finding in
            let day = finding.day
            let searched = days.first { $0.day == day }
            let explained = switch finding.kind {
            case .noOutfit:
                if let piece = day.piece, let context = searched?.context {
                    !Rules.isEligible(piece, for: context)
                } else {
                    !day.occasion.requiredStyles.isEmpty && Self.lacksKit(closet, for: day.occasion)
                }
            default:
                false
            }
            return !explained
        }
    }

    /// No top, bottom, one-piece or pair of shoes with the styles the occasion needs.
    private static func lacksKit(_ closet: [Item], for occasion: Occasion) -> Bool {
        let needed: Set<ItemCategory> = [.top, .bottom, .onePiece, .shoes]
        return !closet.contains {
            needed.contains($0.category) && !$0.styleTags.isDisjoint(with: occasion.requiredStyles)
        }
    }
}
