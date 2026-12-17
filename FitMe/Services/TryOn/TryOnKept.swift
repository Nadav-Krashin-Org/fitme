import CryptoKit
import FitEngine
import Foundation
import os

/// The last try-on picture of each outfit, kept on the phone so opening the outfit again shows it without a new
/// try-on. They live in the photo's own folder (`BodyPhoto.keptFolder`), which goes when the photo is deleted or
/// replaced, and share its lock.
///
/// What the check found of a picture's pieces is kept beside it, for the note under it, in a file of its own that
/// names the picture's key. The picture's file stays as it was: an older FitMe reads everything after the key as the
/// picture, and removes a file it can't read as one.
///
/// A try-on that drew a picture FitMe didn't show (the check refused it, or couldn't check it) is kept the same way, in
/// a third file under the same name, in the picture's place: the newer of the two is the outfit's last try-on.
struct TryOnKept: Sendable {
    let photo: BodyPhoto

    /// A kept picture, and the pieces the check found drawn wrong or left out in it.
    struct Picture: Equatable, Sendable {
        let image: Data
        let findings: [TryOnFinding]
    }

    enum Saved: Equatable {
        case kept
        /// The photo of the user is gone or another: nothing was kept.
        case photoChanged
        /// The photo's revision can't be read now (the phone is locked): nothing was kept, and nothing is known.
        case photoUnreadable
    }

    /// What a kept picture was drawn from: the photo of the user by its revision and, for each piece in wearing
    /// order, how it's worn, its fit and the picture it's prepared from. A new photo of the user, a piece's new studio
    /// photo, another fit or a swap gives another key, so the button shows again instead of a picture of something
    /// else.
    static func key(personRevision: String, outfit: Outfit, pictures: [String: Data]) -> String {
        var hash = SHA256()
        hash.update(data: Data(personRevision.utf8))
        for item in outfit.wearingOrder {
            // A fit other than regular follows the role, after a "/" neither a role nor a fit has: a regular fit, or
            // none, hashes as it did before fits, so a picture kept then is still found.
            let fit = TryOnPiece.fit(of: item).flatMap { $0 == .regular ? nil : "/\($0.rawValue)" } ?? ""
            hash.update(data: Data("|\(TryOnRole(of: item, in: outfit).rawValue)\(fit):".utf8))
            hash.update(data: Data(SHA256.hash(data: pictures[item.id] ?? Data())))
        }
        return hex(hash.finalize())
    }

    /// Keeps `picture` and its `findings` as the outfit's, in place of the one before and its findings. Nothing is
    /// kept when the photo of the user is no longer the one the picture was drawn from: a delete or a new photo that
    /// raced the reply must not get a picture of the old one written back.
    @discardableResult
    func save(
        _ picture: Data,
        findings: [TryOnFinding] = [],
        outfit: String,
        key: String,
        personRevision: String
    ) throws -> Saved {
        try BodyPhoto.lock.withLock {
            switch photo.storedRevisionState {
            case .kept(personRevision): break
            case .unreadable: return .photoUnreadable
            case .kept, .none: return .photoChanged
            }
            // Inside the photo's folder, which is already kept out of backups.
            try FileManager.default.createDirectory(at: photo.keptFolder, withIntermediateDirectories: true)
            // The last picture's findings go first: "Try again" keeps its picture under the same key, and a new
            // picture that then can't be written must leave the last one with no note rather than with this one's.
            try photo.removeIfThere(findingsFile(for: outfit))
            // The newer try-on is the outfit's last.
            try photo.removeIfThere(refusalFile(for: outfit))
            try (Data(key.utf8) + Self.separator + picture).write(to: file(for: outfit), options: BodyPhoto.writing)
            if !findings.isEmpty {
                let found = try JSONEncoder().encode(findings)
                try (Data(key.utf8) + Self.separator + found).write(
                    to: findingsFile(for: outfit),
                    options: BodyPhoto.writing
                )
            }
            return .kept
        }
    }

    /// The outfit's kept picture and its findings, when it was drawn from what `key` says. One drawn from anything
    /// else isn't shown. One that can't be read as a picture (a file cut short, say) is removed with its findings: the
    /// screen would have nothing to show and no button, and would load it again every time the outfit is opened.
    func load(outfit: String, key: String) -> Picture? {
        BodyPhoto.lock.withLock {
            let file = file(for: outfit)
            guard let stored = try? Data(contentsOf: file) else { return nil }
            let head = Data(key.utf8) + Self.separator
            guard stored.starts(with: head) else { return nil }
            let picture = Data(stored.dropFirst(head.count))
            // Absent is the meaning: whatever the decoder's reason, there's no picture in it.
            guard (try? ImagePipeline.decode(picture)) != nil else {
                Logger.tryOn.error("A kept try-on picture couldn't be read, and is removed")
                do {
                    try photo.removeIfThere(file)
                    try photo.removeIfThere(findingsFile(for: outfit))
                } catch {
                    Logger.tryOn.error("A kept try-on picture couldn't be removed: \(String(describing: error))")
                }
                return nil
            }
            return Picture(image: picture, findings: findings(in: findingsFile(for: outfit), head: head))
        }
    }

    /// Keeps `refusal` as the outfit's last try-on, on the same terms as a picture: nothing is kept for a photo of the
    /// user other than the one it was drawn from. `seen` is the outfit's picture file as `mark` gave it when this
    /// try-on began. Nil, and nothing kept, when the outfit's picture is to stay:
    /// - it's of the same pieces' pictures: paid for, and what the outfit shows when it's opened again; a refused or
    ///   unchecked Try again (unchecked is only Claude being down) mustn't take it away;
    /// - it isn't the one there when this try-on began: another screen, or a later try-on, kept it since.
    /// Otherwise the refusal takes its place: a picture of other pieces' pictures (before a studio photo, say) no
    /// longer shows anyway.
    @discardableResult
    func keep(
        _ refusal: TryOnKeptRefusal,
        outfit: String,
        key: String,
        personRevision: String,
        over seen: String?
    ) throws -> Saved? {
        try BodyPhoto.lock.withLock {
            switch photo.storedRevisionState {
            case .kept(personRevision): break
            case .unreadable: return .photoUnreadable
            case .kept, .none: return .photoChanged
            }
            let head = Data(key.utf8) + Self.separator
            // Absent is the meaning: no picture kept is none in the way.
            let picture = try? Data(contentsOf: file(for: outfit), options: .alwaysMapped)
            if let picture, picture.starts(with: head) || Self.hex(SHA256.hash(data: picture)) != seen {
                return nil
            }
            try FileManager.default.createDirectory(at: photo.keptFolder, withIntermediateDirectories: true)
            // The picture goes first: one left beside the refusal would be shown in its place.
            try photo.removeIfThere(file(for: outfit))
            try photo.removeIfThere(findingsFile(for: outfit))
            let kept = try JSONEncoder().encode(refusal)
            try (head + kept).write(to: refusalFile(for: outfit), options: BodyPhoto.writing)
            return .kept
        }
    }

    /// The outfit's picture file as it is now, whatever pieces' pictures it's of, by a hash; nil when there's none.
    /// The file, not the picture this screen last read: under a new key (a piece's new studio photo) none is read,
    /// and the old one is still there.
    func mark(outfit: String) -> String? {
        BodyPhoto.lock.withLock {
            // Absent is the meaning: no file is no picture.
            guard let stored = try? Data(contentsOf: file(for: outfit), options: .alwaysMapped) else { return nil }
            return Self.hex(SHA256.hash(data: stored))
        }
    }

    /// The outfit's kept refusal, when it was of what `key` says. A picture kept for the outfit is newer, and is
    /// shown instead: only an older FitMe, which doesn't know refusals, writes a picture and leaves one.
    func refusal(outfit: String, key: String) -> TryOnKeptRefusal? {
        BodyPhoto.lock.withLock {
            let head = Data(key.utf8) + Self.separator
            // Absent is the meaning: no file is no refusal.
            guard let stored = try? Data(contentsOf: refusalFile(for: outfit)), stored.starts(with: head) else {
                return nil
            }
            do {
                return try JSONDecoder().decode(TryOnKeptRefusal.self, from: Data(stored.dropFirst(head.count)))
            } catch {
                // The button is offered, as if nothing had been kept.
                Logger.tryOn.error("A kept try-on refusal couldn't be read: \(String(describing: error))")
                return nil
            }
        }
    }

    /// The outfit is tried on again: its last refusal is no longer its last try-on, whatever this one ends in. Only
    /// a refusal of the same pictures: a screen showing other ones (stale, or the outfit's other screen) mustn't
    /// erase one it never showed.
    func forgetRefusal(outfit: String, key: String) {
        BodyPhoto.lock.withLock {
            let file = refusalFile(for: outfit)
            // Absent is the meaning: no refusal, or one of other pictures, is nothing to forget.
            guard let stored = try? Data(contentsOf: file), stored.starts(with: Data(key.utf8) + Self.separator) else {
                return
            }
            do {
                try photo.removeIfThere(file)
            } catch {
                // Then it is said again when the outfit is opened, until the next try-on that ends replaces it.
                Logger.tryOn.error("A kept try-on refusal couldn't be removed: \(String(describing: error))")
            }
        }
    }

    /// The findings kept in `file` for the picture whose file starts with `head`. None when there's no file of them
    /// (nothing was found, or the picture was kept before findings were), or it's another key's: an older FitMe
    /// replaced the picture and left the last one's findings.
    private func findings(in file: URL, head: Data) -> [TryOnFinding] {
        // Absent is the meaning: no file is no findings.
        guard let stored = try? Data(contentsOf: file), stored.starts(with: head) else { return [] }
        do {
            return try JSONDecoder().decode([TryOnFinding].self, from: Data(stored.dropFirst(head.count)))
        } catch {
            // The picture is still shown, with no note.
            Logger.tryOn.error("A kept try-on picture's findings couldn't be read: \(String(describing: error))")
            return []
        }
    }

    /// Between the key and the picture in a file.
    private static let separator = Data("\n".utf8)

    /// Named by a hash of the outfit's pieces (`Outfit.compositionID`): item ids aren't file names.
    private func file(for outfit: String) -> URL {
        photo.keptFolder.appending(path: Self.name(of: outfit) + ".tryon")
    }

    /// Beside the outfit's picture, under the same name.
    private func findingsFile(for outfit: String) -> URL {
        photo.keptFolder.appending(path: Self.name(of: outfit) + ".findings")
    }

    private func refusalFile(for outfit: String) -> URL {
        photo.keptFolder.appending(path: Self.name(of: outfit) + ".refusal")
    }

    private static func name(of outfit: String) -> String {
        hex(SHA256.hash(data: Data(outfit.utf8)))
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}

/// A try-on that drew a picture FitMe didn't show. It may have used one of the month's try-ons, so opening the
/// outfit again says what happened rather than offering the button as if nothing had (Nadav, 2026-12-17: "when
/// i go out of the outfit and come back it disappears"). No count: by then it would be stale.
struct TryOnKeptRefusal: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case rejected, unchecked
    }

    let kind: Kind
    var findings: [TryOnFinding] = []
    var counted: Bool?

    /// Nil for every other failure: those say nothing about the outfit, or the app's state shows them already.
    init?(_ error: TryOnError) {
        switch error {
        case let .rejected(findings, counted, _): self.init(kind: .rejected, findings: findings, counted: counted)
        case .unchecked: self.init(kind: .unchecked)
        default: return nil
        }
    }

    init(kind: Kind, findings: [TryOnFinding] = [], counted: Bool? = nil) {
        self.kind = kind
        self.findings = findings
        self.counted = counted
    }

    /// The failure as it's said again, with no count.
    var error: TryOnError {
        switch kind {
        case .rejected: .rejected(findings: findings, counted: counted, remaining: nil)
        case .unchecked: .unchecked(remaining: nil)
        }
    }
}
