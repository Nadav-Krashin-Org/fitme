import Foundation

/// How long a top's sleeves are.
public enum Sleeve: String, Codable, CaseIterable, Sendable {
    case sleeveless, short, long
}

public extension Item {
    /// A top's sleeve length: what the owner set, or else what its name and type say. Nil for anything but a top, and
    /// for a top whose words don't say ("White shirt", "Blue mesh jersey"): an unknown sleeve changes nothing.
    ///
    /// Read from the words, like `isSkirt` and `isSuitPiece`, so no stored tag had to change when layering two tops
    /// needed it.
    var sleeve: Sleeve? {
        category == .top ? ownerSleeve ?? topWords.sleeve : nil
    }

    /// What the name and type alone say, whatever the owner set: what "From its name" on the item screen shows.
    var sleeveFromWords: Sleeve? {
        category == .top ? topWords.sleeve : nil
    }

    /// A top that buttons all the way down, so it can be worn open over another: an oxford, a camp shirt, a linen or
    /// flannel shirt. Not one that is pulled on (a polo, a henley, a tee, a sweatshirt, a running top), and not a
    /// plain "shirt", which proves neither.
    var opensAtFront: Bool {
        category == .top && topWords.opensAtFront
    }

    /// A polo shirt, by its name or type.
    var isPolo: Bool {
        category == .top && topWords.isPolo
    }

    /// A tee or a tank by its name or type, whatever its sleeves: what goes under an open shirt. A short-sleeved
    /// henley or blouse is neither.
    var isTeeOrTank: Bool {
        category == .top && topWords.isTeeOrTank
    }
}

/// What a piece's name and type say about it as a top. Read once, when they are set (`Item.topWords`): the outfit
/// search asks it of every pair of tops in the closet, and reading the words each time took as long as the search.
struct TopWords: Sendable {
    let sleeve: Sleeve?
    let opensAtFront: Bool
    let isPolo: Bool
    /// A tee or a tank by its words: "t-shirt", "tee", "tank top", "singlet", "camisole".
    let isTeeOrTank: Bool
    /// What the words say for a tee under a pulled-on long sleeve (`Layering`).
    let pulledOn: Layering.PulledOnWords
    /// What they say for a short-sleeve tee over a long sleeve (`Layering`).
    let shortOverLong: Layering.ShortOverLongWords

    init(name: String, type: String?) {
        let words = GarmentWords(name: name, type: type)
        sleeve = words.sleeve
        opensAtFront = words.opensAtFront
        isPolo = words.has("polo")
        isTeeOrTank = words.isTee || words.hasAny(of: ["tank", "singlet", "camisole", "cami"])
        pulledOn = Layering.PulledOnWords(words)
        shortOverLong = Layering.ShortOverLongWords(words, pulledOn)
    }
}

/// A piece's name and type as whole words, so "tee" isn't found in "steel" or "cami" in "camp". Hyphens separate
/// words ("t-shirt", "long-sleeve") and a plural or "-ed" ending is dropped ("tees", "sleeved").
struct GarmentWords {
    private let words: [String]

    init(name: String, type: String?) {
        words = "\(name) \(type ?? "")".lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map { Self.stem(String($0)) }
    }

    private static func stem(_ word: String) -> String {
        if word == "sleeved" || word == "sleeves" {
            return "sleeve"
        }
        return word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : word
    }

    func has(_ word: String) -> Bool {
        words.contains(word)
    }

    /// Two words one after the other.
    func has(_ first: String, _ second: String) -> Bool {
        zip(words, words.dropFirst()).contains { $0 == first && $1 == second }
    }

    func hasAny(of candidates: [String]) -> Bool {
        candidates.contains(where: has)
    }

    var isTee: Bool {
        has("tee") || has("tshirt") || has("t", "shirt")
    }

    var isButtoned: Bool {
        has("button", "down") || has("button", "up") || has("button", "front") || has("buttonfront")
    }

    /// "3/4-sleeve", "three-quarter sleeve", "¾ sleeve".
    var saysThreeQuarterSleeve: Bool {
        has("quarter", "sleeve") || (has("3", "4") && has("4", "sleeve")) || has("¾", "sleeve")
    }

    var isCampShirt: Bool {
        has("camp") && (has("shirt") || has("collar"))
    }

    /// The first that matches decides: a word for no sleeves, then the length spelled out ("long-sleeve tee"), then a
    /// kind of top that is short-sleeved as a rule, then one that is long-sleeved.
    var sleeve: Sleeve? {
        if hasAny(of: ["tank", "singlet", "sleeveless", "camisole", "cami"]) {
            return .sleeveless
        }
        if has("short", "sleeve") || has("shortsleeve") {
            return .short
        }
        if has("long", "sleeve") || has("longsleeve") {
            return .long
        }
        // Three-quarter sleeves are neither long nor short where two tops layer (`Layering`), so a piece that says so
        // has no known length here either, a tee or a henley alike.
        if saysThreeQuarterSleeve {
            return nil
        }
        // A henley typed "t-shirt" is still long-sleeved: that is how a shop files it, not its sleeve. How two tops
        // layer reads it so, and the rule against a short sleeve over a short one must agree.
        if has("henley") {
            return .long
        }
        // A polo sweater is a knit with a polo collar, long-sleeved; a knit polo is still a polo shirt.
        let isPoloShirt = has("polo") && !hasAny(of: ["sweater", "sweatshirt"])
        if isTee || isPoloShirt || isCampShirt {
            return .short
        }
        let long = [
            "henley",
            "oxford",
            "buttondown",
            "flannel",
            "chambray",
            "turtleneck",
            "baselayer",
            "rugby",
            "sweater",
            "sweatshirt",
            "hoodie",
        ]
        if hasAny(of: long) || isButtoned || has("dress", "shirt") || has("band", "collar") || has("base", "layer")
            || (has("linen") && has("shirt")) {
            return .long
        }
        return nil
    }

    var opensAtFront: Bool {
        let pulledOn = ["polo", "henley", "sweatshirt", "sweater", "hoodie", "tank", "singlet", "running", "training"]
        guard !isTee, !hasAny(of: pulledOn) else { return false }
        return hasAny(of: ["oxford", "buttondown", "flannel", "chambray"]) || isButtoned || isCampShirt
            || has("band", "collar") || (has("shirt") && hasAny(of: ["dress", "linen", "denim"]))
    }
}
