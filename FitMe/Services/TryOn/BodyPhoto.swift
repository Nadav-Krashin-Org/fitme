import CoreGraphics
import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

/// Why a photo can't be kept as the one try-ons are drawn from.
enum BodyPhotoError: Error, Equatable {
    case unreadable
    /// Wider than tall, or square: the proxy takes an upright photo only.
    case landscape
    /// Under 1,000 pixels tall: the face would be too small to keep, and the proxy refuses it.
    case tooSmall
}

/// The photo of the user that try-ons are drawn from: one JPEG on the phone, in its own folder beside the closet's
/// store, never in it. The closet export copies the store alone (`ClosetSnapshot`), so the photo can't be in an
/// export, and it's kept out of device backups. It leaves the phone only inside a try-on request.
struct BodyPhoto: Sendable {
    /// The photo as kept, and the revision it was saved under.
    struct Kept: Equatable, Sendable {
        let jpeg: Data
        let revision: String
    }

    /// The proxy's limits (`server/claude-proxy/src/tryon.ts`): the long side at most this, and at least
    /// `leastHeight` tall.
    static let longestSide = 1536
    static let leastHeight = 1000

    /// How the photo and its revision are written: whole or not at all, and unreadable while the phone is locked.
    static let writing: Data.WritingOptions = [.atomic, .completeFileProtection]

    /// Where the `TryOn` folder is made: Application Support in the app, a temporary folder in tests.
    let root: URL

    static let live = BodyPhoto(root: .applicationSupportDirectory)

    /// One at a time, for every store: the photo and its revision are two files, and a save overlapping another save,
    /// a load or a delete could leave or read one save's photo with another's revision.
    private static let lock = NSLock()

    private var folder: URL {
        root.appending(path: "TryOn")
    }

    private var file: URL {
        folder.appending(path: "person.jpg")
    }

    private var revisionFile: URL {
        folder.appending(path: "person.revision")
    }

    /// The try-on pictures kept for outfits. Each was drawn from one photo, so they go when the photo does.
    var keptFolder: URL {
        folder.appending(path: "kept")
    }

    /// The photo with nothing but its pixels: drawn upright into a new bitmap, the long side at most 1,536 pixels, and
    /// encoded afresh, so where and when it was taken and every other field of the original are gone.
    static func reencoded(_ photo: Data) throws -> Data {
        let upright: CGImage
        do {
            upright = try ImagePipeline.orientedImage(from: photo, maxPixels: longestSide)
        } catch {
            throw BodyPhotoError.unreadable
        }
        guard upright.height > upright.width else { throw BodyPhotoError.landscape }
        guard upright.height >= leastHeight else { throw BodyPhotoError.tooSmall }
        guard let context = ImagePipeline.rgbaContext(width: upright.width, height: upright.height) else {
            throw BodyPhotoError.unreadable
        }
        // White under anything see-through: a JPEG has no transparency, and black would show instead.
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: upright.width, height: upright.height))
        context.draw(upright, in: CGRect(x: 0, y: 0, width: upright.width, height: upright.height))
        guard let pixels = context.makeImage(), let jpeg = try? ImagePipeline.encode(pixels, as: .jpeg) else {
            throw BodyPhotoError.unreadable
        }
        return jpeg
    }

    /// Keeps `photo`, re-encoded, in place of any photo before it, under a new revision. The try-on pictures kept
    /// from the photo before go: they show another photo.
    @discardableResult
    func save(_ photo: Data) throws -> Kept {
        // Outside the lock: re-encoding is the slow part, and touches no file.
        let jpeg = try Self.reencoded(photo)
        return try Self.lock.withLock {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var excluded = folder
            try excluded.setResourceValues(values)
            try removeIfThere(keptFolder)
            // The revision goes first: a photo without one would be sent with nothing to tell it from the next.
            try removeIfThere(revisionFile)
            try jpeg.write(to: file, options: Self.writing)
            let revision = UUID().uuidString
            try Data(revision.utf8).write(to: revisionFile, options: Self.writing)
            return Kept(jpeg: jpeg, revision: revision)
        }
    }

    /// The photo and its revision, or nil when there is none (or the phone is locked: the files can't be read then).
    func load() -> Kept? {
        Self.lock.withLock {
            guard let revision = storedRevision, let jpeg = try? Data(contentsOf: file) else { return nil }
            return Kept(jpeg: jpeg, revision: revision)
        }
    }

    /// The kept photo's revision: a new one with every save, none once it's deleted. A try-on carries the revision
    /// it was built from, and is neither sent nor kept once the photo's is another.
    var revision: String? {
        Self.lock.withLock { storedRevision }
    }

    /// Removes the photo, its revision and every try-on picture kept from it.
    func delete() throws {
        try Self.lock.withLock {
            try removeIfThere(revisionFile)
            try removeIfThere(file)
            try removeIfThere(keptFolder)
        }
    }

    /// Read with the lock held.
    private var storedRevision: String? {
        guard let data = try? Data(contentsOf: revisionFile) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func removeIfThere(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Already gone: nothing to remove.
        }
    }
}
