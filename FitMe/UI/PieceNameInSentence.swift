import Foundation

extension String {
    /// A piece's name inside a sentence: "Swap black jeans for the Breton stripe tee". Lowercasing the whole name read
    /// "breton stripe tee" and "levi's 501"; leaving it alone read "the Black leather jacket". So each plain word
    /// loses its capital, as all of a name made from its type does ("Training Tee", `TaggingService`), and a word
    /// with a mark, a digit or another capital in it ("Arc'teryx", "501", "APC") is kept as written, as are a lone
    /// capital ("T-shirt", "V-neck") and proper nouns. Spaces around the name are dropped: they'd show in a toast.
    var inSentence: String {
        var said = ""
        var word = ""
        for character in trimmingCharacters(in: .whitespacesAndNewlines) {
            if character.isWhitespace {
                said += Self.inSentence(word: word) + String(character)
                word = ""
            } else {
                word.append(character)
            }
        }
        return said + Self.inSentence(word: word)
    }

    private static func inSentence(word: String) -> String {
        word.split(separator: "-", omittingEmptySubsequences: false)
            .map(inSentence(part:))
            .joined(separator: "-")
    }

    private static func inSentence(part: Substring) -> String {
        // A possessive is as plain as its word: "Men's tee" is "men's tee".
        let stem = part.hasSuffix("'s") || part.hasSuffix("’s") ? part.dropLast(2) : part
        guard let first = stem.first,
              first.isUppercase,
              stem.count > 1,
              stem.dropFirst().allSatisfy({ $0.isLetter && $0.isLowercase }),
              !properWords.contains(String(part))
        else { return String(part) }
        return first.lowercased() + part.dropFirst()
    }

    /// Words in clothing names that keep their capital: a place, a people, or a brand that looks like a plain word's
    /// possessive. The tagging prompt writes shoe and shirt types in lower case ("Black chelsea boots", "White oxford
    /// shirt"), so those aren't here. A brand with nothing but its capital to mark it ("Nike") can't be told from a
    /// plain word, and is lowercased as before.
    private static let properWords: Set<String> = [
        "Aran", "Breton", "Cuban", "Fair", "Guernsey", "Harris", "Hawaiian", "Isle", "Levi's", "Levi’s", "Panama",
        "Shetland",
    ]
}
