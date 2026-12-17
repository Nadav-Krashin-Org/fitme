import Foundation

/// The set file: which photos of people, which outfits, and who tries what.
struct TryOnSet: Decodable, Equatable {
    struct Person: Decodable, Equatable {
        let id: String
        /// An absolute path.
        let photo: String
    }

    struct Piece: Decodable, Equatable {
        /// An absolute path: a cutout or a photo of the piece.
        let image: String
        /// One of the proxy's roles ("top", "underTop", ...), as the app sends them.
        let role: String
        /// How a piece of clothing is cut ("slim", "regular", "relaxed", "oversized"), as the app sends it. None:
        /// sent with no fit, as the app before fits did.
        var fit: String?

        /// The app's `Fit` cases and the roles that take one (`TryOnRole.takesFit`): this file can't see the app's
        /// types, and a test keeps these the same.
        static let fits: Set<String> = ["slim", "regular", "relaxed", "oversized"]
        static let clothes: Set<String> = ["underTop", "top", "onePiece", "layer", "outerLayer", "bottom"]
    }

    struct Outfit: Decodable, Equatable {
        let id: String
        let pieces: [Piece]
    }

    let people: [Person]
    let outfits: [Outfit]
    /// Pairs of a person's id and an outfit's id.
    let runs: [[String]]
}

/// A set checked against the options, ready to run: every run names a person and an outfit the set has.
struct TryOnPlan: Equatable {
    struct Run: Equatable {
        let person: TryOnSet.Person
        let outfit: TryOnSet.Outfit
    }

    let runs: [Run]
    /// Whether `--live` was given: nothing is sent without it.
    let sends: Bool

    /// Reads the set file and checks it. Refuses a set file or an output folder inside any git checkout, and a set
    /// with more runs than `--max`, before anything is prepared or sent.
    static func load(_ options: TryOnRunnerOptions) throws -> TryOnPlan {
        for path in [options.set, options.out] {
            let resolved = CheckoutGuard.resolved(path)
            if let repository = CheckoutGuard.gitCheckout(holding: resolved) {
                throw TryOnRunnerError.insideGitCheckout(resolved.path, repository: repository.path)
            }
        }
        let data: Data
        do {
            data = try Data(contentsOf: options.set)
        } catch {
            throw TryOnRunnerError.unreadableSet(error.localizedDescription)
        }
        let set: TryOnSet
        do {
            set = try JSONDecoder().decode(TryOnSet.self, from: data)
        } catch {
            throw TryOnRunnerError.unreadableSet("it isn't the JSON the usage shows")
        }
        return try TryOnPlan(set, options: options)
    }

    init(_ set: TryOnSet, options: TryOnRunnerOptions) throws {
        guard Set(set.people.map(\.id)).count == set.people.count else {
            throw TryOnRunnerError.invalidSet("two people share an id")
        }
        guard Set(set.outfits.map(\.id)).count == set.outfits.count else {
            throw TryOnRunnerError.invalidSet("two outfits share an id")
        }
        // The ids name the files written: nothing in them may leave the output folder.
        let names = set.people.map(\.id) + set.outfits.map(\.id)
        guard names.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || "-_".contains($0) } })
        else { throw TryOnRunnerError.invalidSet("ids are letters, digits, - and _ only") }
        for path in set.people.map(\.photo) + set.outfits.flatMap(\.pieces).map(\.image) where !path.hasPrefix("/") {
            throw TryOnRunnerError.invalidSet("\(path) isn't an absolute path")
        }
        if let empty = set.outfits.first(where: \.pieces.isEmpty) {
            throw TryOnRunnerError.invalidSet("outfit \(empty.id) has no pieces")
        }
        // The proxy refuses either, and a run refused there is a drawing asked for nothing.
        for outfit in set.outfits {
            for piece in outfit.pieces {
                guard let fit = piece.fit else { continue }
                guard TryOnSet.Piece.fits.contains(fit)
                else { throw TryOnRunnerError.invalidSet("\(outfit.id): no fit \"\(fit)\"") }
                guard TryOnSet.Piece.clothes.contains(piece.role) else {
                    throw TryOnRunnerError.invalidSet("\(outfit.id): a fit is only for clothes, not the \(piece.role)")
                }
            }
        }
        // A photo of a person is as private as the set file that names it.
        for photo in set.people.map(\.photo) {
            let resolved = CheckoutGuard.resolved(URL(fileURLWithPath: photo))
            if let repository = CheckoutGuard.gitCheckout(holding: resolved) {
                throw TryOnRunnerError.insideGitCheckout(resolved.path, repository: repository.path)
            }
        }
        runs = try set.runs.map { pair in
            guard pair.count == 2 else { throw TryOnRunnerError.invalidSet("a run is [person, outfit]") }
            guard let person = set.people.first(where: { $0.id == pair[0] }) else {
                throw TryOnRunnerError.invalidSet("no person \(pair[0])")
            }
            guard let outfit = set.outfits.first(where: { $0.id == pair[1] }) else {
                throw TryOnRunnerError.invalidSet("no outfit \(pair[1])")
            }
            return Run(person: person, outfit: outfit)
        }
        if let max = options.max, runs.count > max {
            throw TryOnRunnerError.tooManyRuns(runs: runs.count, max: max)
        }
        sends = options.live
    }

    /// Each run's outcome from `send`, in order; none, and `send` never called, without `--live`.
    func outcomes<Outcome>(send: (Run) async -> Outcome) async -> [Outcome] {
        guard sends else { return [] }
        var all: [Outcome] = []
        for run in runs {
            await all.append(send(run))
        }
        return all
    }
}
