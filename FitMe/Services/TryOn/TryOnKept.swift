import CryptoKit
import FitEngine
import Foundation
import os

/// The last try-on picture of each outfit, kept on the phone so opening the outfit again shows it without a new
/// try-on. They live in the photo's own folder (`BodyPhoto.keptFolder`), which goes when the photo is deleted or
/// replaced, and share its lock.
struct TryOnKept: Sendable {
    let photo: BodyPhoto

    enum Saved: Equatable {
        case kept
        /// The photo of the user is gone or another: nothing was kept.
        case photoChanged
        /// The photo's revision can't be read now (the phone is locked): nothing was kept, and nothing is known.
        case photoUnreadable
    }

    /// What a kept picture was drawn from: the photo of the user by its revision and, for each piece in wearing
    /// order, how it's worn and the picture it's prepared from. A new photo of the user, a piece's new studio photo
    /// or a swap gives another key, so the button shows again instead of a picture of something else.
    static func key(personRevision: String, outfit: Outfit, pictures: [String: Data]) -> String {
        var hash = SHA256()
        hash.update(data: Data(personRevision.utf8))
        for item in outfit.wearingOrder {
            hash.update(data: Data("|\(TryOnRole(of: item, in: outfit).rawValue):".utf8))
            hash.update(data: Data(SHA256.hash(data: pictures[item.id] ?? Data())))
        }
        return hex(hash.finalize())
    }

    /// Keeps `picture` as the outfit's, in place of the one before. Nothing is kept, and false comes back, when the
    /// photo of the user is no longer the one the picture was drawn from: a delete or a new photo that raced the
    /// reply must not get a picture of the old one written back.
    @discardableResult
    func save(_ picture: Data, outfit: String, key: String, personRevision: String) throws -> Saved {
        try BodyPhoto.lock.withLock {
            switch photo.storedRevisionState {
            case .kept(personRevision): break
            case .unreadable: return .photoUnreadable
            case .kept, .none: return .photoChanged
            }
            // Inside the photo's folder, which is already kept out of backups.
            try FileManager.default.createDirectory(at: photo.keptFolder, withIntermediateDirectories: true)
            try (Data(key.utf8) + Self.separator + picture).write(to: file(for: outfit), options: BodyPhoto.writing)
            return .kept
        }
    }

    /// The outfit's kept picture, when it was drawn from what `key` says. One drawn from anything else isn't shown.
    /// One that can't be read as a picture (a file cut short, say) is removed: the screen would have nothing to show
    /// and no button, and would load it again every time the outfit is opened.
    func load(outfit: String, key: String) -> Data? {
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
                    try FileManager.default.removeItem(at: file)
                } catch {
                    Logger.tryOn.error("A kept try-on picture couldn't be removed: \(String(describing: error))")
                }
                return nil
            }
            return picture
        }
    }

    /// Between the key and the picture in a file.
    private static let separator = Data("\n".utf8)

    /// Named by a hash of the outfit's pieces (`Outfit.compositionID`): item ids aren't file names.
    private func file(for outfit: String) -> URL {
        photo.keptFolder.appending(path: Self.hex(SHA256.hash(data: Data(outfit.utf8))) + ".tryon")
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}
