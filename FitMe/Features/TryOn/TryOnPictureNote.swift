import Foundation

/// The line under a try-on's picture when the check found a piece drawn wrong or left out. The proxy shows such a
/// picture rather than none: Nadav (2026-12-17) would rather see what came out "with a small note about what came out
/// not the best". At most two short sentences: what didn't come out right, then what Google left out, or, when it left
/// out nothing, advice that fits each piece's picture.
enum TryOnPictureNote {
    /// What to say of `findings`, or nil when none is about a piece. `pieces` are those of the request the picture was
    /// drawn from, in its own order: the check numbers them from 1, and a number they don't have names no piece.
    static func text(_ findings: [TryOnFinding], pieces: [TryOnPieceName]) -> String? {
        let missing = Found(.pieceMissing, in: findings, pieces: pieces)
        let wrong = Found(.pieceWrong, in: findings, pieces: pieces, besides: missing)
        var sentences: [String] = []
        if let pieces = wrong.pieces {
            sentences.append("\(pieces.prefix(1).uppercased())\(pieces.dropFirst()) didn't come out quite right.")
        }
        // Said as who left it out: "is missing" read wrong for a plural name ("The black jeans is missing").
        if let pieces = missing.pieces {
            sentences.append("Google left out \(pieces).")
        } else if wrong.pieces != nil {
            sentences.append(advice(for: wrong.named))
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: " ")
    }

    /// A studio photo shows a piece alone on white, which is easier to copy: make one of a piece shown by the owner's
    /// own photo, show the one a piece has (Nadav, 2026-12-17: told to make one "but is already is"). A piece shown by
    /// its studio photo or a shop's has nothing better to give, nor does a finding with no piece: trying again does.
    /// Said once, naming the pieces when it isn't for all of them.
    private static func advice(for wrong: [TryOnPieceName]) -> String {
        let own = wrong.filter { $0.picture == .own }
        let notShown = wrong.filter { $0.picture == .studioNotShown }
        switch (own.isEmpty, notShown.isEmpty) {
        case (true, true):
            return "Trying again may draw it better."
        case (false, true):
            let them = own.count == wrong.count ? (own.count == 1 ? "it" : "them") : "the \(list(own))"
            return "\(studioPhotosOf(own)) \(them) can help."
        case (true, false):
            if notShown.count == wrong.count {
                return "Showing \(notShown.count == 1 ? "its studio photo" : "their studio photos") can help."
            }
            return "Showing \(studioPhotos(of: notShown)) can help."
        case (false, false):
            return "\(studioPhotosOf(own)) the \(list(own)) can help, and so can showing \(studioPhotos(of: notShown))."
        }
    }

    /// "A studio photo of" one piece, "Studio photos of" several: one photo doesn't show two pieces.
    private static func studioPhotosOf(_ pieces: [TryOnPieceName]) -> String {
        pieces.count == 1 ? "A studio photo of" : "Studio photos of"
    }

    /// "the studio photo of the navy quarter zip", "the studio photos of the navy quarter zip and grey joggers".
    private static func studioPhotos(of pieces: [TryOnPieceName]) -> String {
        "the studio photo\(pieces.count == 1 ? "" : "s") of the \(list(pieces))"
    }

    /// "white tee", "white tee and band hoodie", "white tee, band hoodie and black jeans".
    fileprivate static func list(_ pieces: [TryOnPieceName]) -> String {
        let names = pieces.map { $0.name.lowercased() }
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }
}

/// The findings of one problem: the pieces they name, and whether any named none the request had.
private struct Found {
    /// In the request's order, each once.
    let named: [TryOnPieceName]
    let hasUnnamed: Bool
    private let numbers: Set<Int>

    /// `missing`: what was found left out, which isn't also said to have come out wrong. A piece left out can't have
    /// come out at all, and "part of the outfit" twice would say nothing more.
    init(
        _ problem: TryOnFinding.Problem,
        in findings: [TryOnFinding],
        pieces: [TryOnPieceName],
        besides missing: Found? = nil
    ) {
        let found = findings.filter { $0.problem == problem }.map { finding in
            // The number is the proxy's. It's checked before 1 is taken from it: the least `Int` would trap.
            finding.piece.flatMap { $0 >= 1 && pieces.indices.contains($0 - 1) ? $0 : nil }
        }
        numbers = Set(found.compactMap(\.self)).subtracting(missing?.numbers ?? [])
        named = numbers.sorted().map { pieces[$0 - 1] }
        let missingOnlyUnnamed = missing.map { $0.numbers.isEmpty && $0.hasUnnamed } ?? false
        hasUnnamed = found.contains(nil) && !missingOnlyUnnamed
    }

    /// "the band hoodie", "part of the outfit" when no piece could be named, or nil when nothing was found. A piece
    /// that can be named says more than "part of the outfit", which is then left out.
    var pieces: String? {
        if !named.isEmpty {
            return "the " + TryOnPictureNote.list(named)
        }
        return hasUnnamed ? "part of the outfit" : nil
    }
}
