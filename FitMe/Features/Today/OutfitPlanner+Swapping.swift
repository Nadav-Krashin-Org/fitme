import FitEngine
import Foundation

extension OutfitPlanner {
    /// Swaps on Today come from the whole closet and replace the suggestion in place. They are scored for the day
    /// the outfit was (`scoredFor`), which the open detail explains them by, whatever the controls say by then.
    /// They go only into the list the detail was opened on (`list`): a new search can show the same clothes, as a
    /// stand-in for another occasion, and the open detail still explains them as they were. The closet and profile
    /// are read when a swap is asked for: a piece can be sent to the laundry from the open detail.
    static func swapping(
        model: TodayModel,
        scoredFor: OutfitContext?,
        list: TodayModel.ShownList,
        closet: @escaping () -> [Item],
        profile: @escaping () -> StyleProfile
    ) -> OutfitDetailView.Swapping {
        .init(
            options: { piece, outfit in
                model.swapOptions(
                    replacing: piece,
                    in: outfit,
                    closet: closet(),
                    profile: profile(),
                    scoredFor: scoredFor,
                    listedIn: list
                )
            },
            additions: { kind, outfit in
                model.additions(
                    of: kind,
                    to: outfit,
                    closet: closet(),
                    profile: profile(),
                    scoredFor: scoredFor,
                    listedIn: list
                )
            },
            // A swap of a piece is judged again as things are now; an extra added only needs its list on screen.
            apply: { from, swapped, piece in
                guard let piece else { return model.replace(from, with: swapped, in: list) ? swapped : nil }
                let now = model.swapOptions(
                    replacing: piece,
                    in: from,
                    closet: closet(),
                    profile: profile(),
                    scoredFor: scoredFor,
                    listedIn: list
                )
                return model.applySwap(swapped, judgedNow: now, for: from, in: list)
            },
            isCurrent: { model.isShown($0, in: list) },
            offersSwaps: { model.offersSwaps(of: $0) }
        )
    }
}
