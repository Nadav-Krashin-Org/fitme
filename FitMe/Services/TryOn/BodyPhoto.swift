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

/// What the phone can say of the kept photo's revision right now.
enum PhotoRevision: Equatable, Sendable {
    case kept(String)
    /// No photo: never added, or deleted.
    case none
    /// There is one, and it can't be read: the files are protected while the phone is locked. Not the same as gone.
    case unreadable

    /// Whether the photo is known to be another than the one of `revision`, or gone. False while it can't be read.
    func isOther(than revision: String) -> Bool {
        switch self {
        case let .kept(now): now != revision
        case .none: true
        case .unreadable: false
        }
    }
}

/// The photo of the user that try-ons are drawn from: one JPEG on the phone, in its own folder beside the closet's
/// store, never in it. The closet export copies the store alone (`ClosetSnapshot`), so the photo can't be in an
/// export, and it's kept out of device backups. It leaves the phone only inside a try-on request.
struct BodyPhoto: Sendable {
    /// The photo as kept, and the revision it was saved under.
    struct Kept: Equatable, Sendable {
        let jpeg: Data
        let revision: String
        /// What the check on the phone warned of when the photo was kept. None for a photo kept before warnings were.
        var warnings: [BodyPhotoWarning] = []
    }

    /// A photo re-encoded and ready to keep. Only `prepare` makes one, so nothing is kept that didn't go through it:
    /// the photo screen checks these very bytes before they're saved.
    struct Prepared: Equatable, Sendable {
        let jpeg: Data

        fileprivate init(jpeg: Data) {
            self.jpeg = jpeg
        }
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
    static let lock = NSLock()

    private var folder: URL {
        root.appending(path: "TryOn")
    }

    private var file: URL {
        folder.appending(path: "person.jpg")
    }

    private var revisionFile: URL {
        folder.appending(path: "person.revision")
    }

    /// What the check on the phone warned of when the photo was kept (`BodyPhotoWarning`), as a JSON list of names.
    /// Beside the photo and written with it, so the photo screen says it again every time, not only on the day the
    /// photo was picked.
    private var warningsFile: URL {
        folder.appending(path: "person.warnings")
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
        try save(Self.prepare(photo))
    }

    /// `photo` re-encoded (`reencoded`), to check before it's kept.
    static func prepare(_ photo: Data) throws -> Prepared {
        try Prepared(jpeg: reencoded(photo))
    }

    /// Keeps a prepared photo as it is, with no second re-encode: what was checked is what's kept and sent.
    @discardableResult
    func save(_ prepared: Prepared, warnings: [BodyPhotoWarning] = []) throws -> Kept {
        let jpeg = prepared.jpeg
        return try Self.lock.withLock {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var excluded = folder
            try excluded.setResourceValues(values)
            try removeIfThere(keptFolder)
            // The revision goes first: a photo without one would be sent with nothing to tell it from the next.
            try removeIfThere(revisionFile)
            // The last photo's warnings go before the new photo is there, and the new ones are written before its
            // revision: a photo that loads never has another photo's warnings.
            try removeIfThere(warningsFile)
            try jpeg.write(to: file, options: Self.writing)
            try JSONEncoder().encode(warnings.map(\.rawValue)).write(to: warningsFile, options: Self.writing)
            let revision = UUID().uuidString
            try Data(revision.utf8).write(to: revisionFile, options: Self.writing)
            return Kept(jpeg: jpeg, revision: revision, warnings: warnings)
        }
    }

    /// The photo and its revision, or nil when there is none (or the phone is locked: the files can't be read then).
    func load() -> Kept? {
        Self.lock.withLock {
            guard let revision = storedRevision, let jpeg = try? Data(contentsOf: file) else { return nil }
            return Kept(jpeg: jpeg, revision: revision, warnings: storedWarnings)
        }
    }

    /// The kept photo's revision: a new one with every save, none once it's deleted. A try-on carries the revision
    /// it was built from, and is neither sent nor kept once the photo's is another.
    var revision: String? {
        Self.lock.withLock { storedRevision }
    }

    /// The photo's revision and what it was warned of, read as one: read apart, a photo replaced in between would
    /// pair the old photo's revision with the new one's warnings.
    var marks: (revision: PhotoRevision, warnings: [BodyPhotoWarning]) {
        Self.lock.withLock {
            let revision = storedRevisionState
            guard case .kept = revision else { return (revision, []) }
            return (revision, storedWarnings)
        }
    }

    /// What the kept photo was warned of. None for a photo kept before warnings were, and while the phone is locked.
    var warnings: [BodyPhotoWarning] {
        Self.lock.withLock { storedRevision == nil ? [] : storedWarnings }
    }

    /// Removes every try-on picture kept from the photo, the photo, and its revision. The revision goes last: if a
    /// step fails, what's left is still a photo with its revision, which the screens show and Delete can finish.
    func delete() throws {
        try Self.lock.withLock {
            try removeIfThere(keptFolder)
            try removeIfThere(file)
            try removeIfThere(warningsFile)
            try removeIfThere(revisionFile)
        }
    }

    /// Whether anything of the photo is on the phone: the photo, its revision or pictures kept from it. "Delete my
    /// photo" is offered on this, not on `load`, so a delete that stopped half-way can always be finished.
    var hasAnything: Bool {
        Self.lock.withLock {
            [file, revisionFile, warningsFile, keptFolder].contains { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    /// Whether the kept photo is the one of `revision`, and still there: its revision alone stays behind a delete that
    /// stopped half-way. False while it can't be read.
    func holds(_ revision: String) -> Bool {
        Self.lock.withLock { storedRevision == revision && FileManager.default.fileExists(atPath: file.path) }
    }

    /// The revision, telling a photo that's gone from one that can't be read now (`PhotoRevision`).
    var revisionState: PhotoRevision {
        Self.lock.withLock { storedRevisionState }
    }

    /// Read with the lock held.
    var storedRevision: String? {
        if case let .kept(revision) = storedRevisionState {
            revision
        } else {
            nil
        }
    }

    /// Read with the lock held.
    var storedRevisionState: PhotoRevision {
        guard FileManager.default.fileExists(atPath: revisionFile.path) else { return .none }
        guard let data = try? Data(contentsOf: revisionFile), let revision = String(data: data, encoding: .utf8) else {
            return .unreadable
        }
        return .kept(revision)
    }

    /// Read with the lock held. None when there's no file (a photo kept before warnings were) or it can't be read; a
    /// name this app doesn't know is left out.
    private var storedWarnings: [BodyPhotoWarning] {
        // Absent is the meaning: no file, or one that can't be read now, is a photo with nothing to say about it.
        guard let data = try? Data(contentsOf: warningsFile),
              let names = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return names.compactMap(BodyPhotoWarning.init(rawValue:))
    }

    /// Removes `url`, when there's anything there. Also for the files kept in this photo's folder (`TryOnKept`).
    func removeIfThere(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch CocoaError.fileNoSuchFile {
            // Already gone: nothing to remove.
        }
    }
}
