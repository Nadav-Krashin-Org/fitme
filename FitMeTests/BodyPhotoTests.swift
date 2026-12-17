import Foundation
import ImageIO
import Testing
@testable import FitMe

/// The photo of the user: kept on the phone alone, with nothing in the file but its pixels.
struct BodyPhotoTests {
    private let root: URL
    private let store: BodyPhoto

    init() throws {
        root = try TryOnFixtures.folder()
        store = BodyPhoto(root: root)
    }

    private var file: URL {
        root.appending(path: "TryOn/person.jpg")
    }

    @Test func aBigPhotoIsScaledToTheProxysLimit() throws {
        let kept = try store.save(TryOnFixtures.cameraJPEG(width: 3000, height: 4000))

        let image = try ImagePipeline.decode(kept.jpeg)
        #expect((image.width, image.height) == (1152, 1536))
        #expect(try Data(contentsOf: file) == kept.jpeg)
        #expect(kept.jpeg.starts(with: [0xFF, 0xD8]))
    }

    /// The fixture really carries what a camera writes, and none of it is in the kept file.
    @Test func whereAndWhenItWasTakenAreGone() throws {
        let original = TryOnFixtures.cameraJPEG(width: 1500, height: 2000)
        let before = TryOnFixtures.properties(of: original)
        #expect(before[kCGImagePropertyGPSDictionary] != nil)
        #expect((before[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifDateTimeOriginal] !=
            nil)
        #expect((before[kCGImagePropertyTIFFDictionary] as? [CFString: Any])?[kCGImagePropertyTIFFMake] != nil)

        let kept = try store.save(original)

        // What's on disk, read back: the re-encoded bytes and not the camera's.
        let onDisk = try Data(contentsOf: file)
        #expect(onDisk == kept.jpeg)
        #expect(try onDisk == (BodyPhoto.reencoded(original)))
        #expect(onDisk != original)
        let after = TryOnFixtures.properties(of: onDisk)
        #expect(after[kCGImagePropertyGPSDictionary] == nil)
        #expect(after[kCGImagePropertyTIFFDictionary] == nil)
        let exif = after[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] == nil)
        #expect(exif[kCGImagePropertyExifLensModel] == nil)
        for text in ["TestCam", "A test lens", "2026:12:01"] {
            #expect(original.range(of: Data(text.utf8)) != nil, "the camera's file holds \(text)")
            #expect(onDisk.range(of: Data(text.utf8)) == nil, "\(text) is still in the file")
        }
    }

    /// A phone stores a portrait photo on its side with an orientation to turn it by: the kept one is upright, with
    /// no orientation left to apply.
    @Test func aPhotoStoredOnItsSideIsKeptUpright() throws {
        let kept = try store.save(TryOnFixtures.cameraJPEG(width: 2000, height: 1500, orientation: 6))

        let image = try ImagePipeline.decode(kept.jpeg)
        #expect((image.width, image.height) == (1152, 1536))
        let orientation = TryOnFixtures.properties(of: kept.jpeg)[kCGImagePropertyOrientation] as? Int
        #expect(orientation == nil || orientation == 1)
    }

    @Test func aLandscapeOrSmallOrUnreadablePhotoIsRefusedAndNothingIsKept() {
        #expect(throws: BodyPhotoError.landscape) {
            try store.save(TryOnFixtures.cameraJPEG(width: 2000, height: 1500))
        }
        #expect(throws: BodyPhotoError.landscape) {
            try store.save(TryOnFixtures.cameraJPEG(width: 1200, height: 1200))
        }
        #expect(throws: BodyPhotoError.tooSmall) {
            try store.save(TryOnFixtures.cameraJPEG(width: 600, height: 999))
        }
        #expect(throws: BodyPhotoError.unreadable) { try store.save(Data("not a photo".utf8)) }
        #expect(store.load() == nil)
        #expect(store.revision == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
    }

    @Test func exactlyAThousandPixelsTallIsEnough() throws {
        let kept = try store.save(TryOnFixtures.cameraJPEG(width: 750, height: 1000))
        let image = try ImagePipeline.decode(kept.jpeg)
        #expect((image.width, image.height) == (750, 1000))
    }

    /// The Simulator keeps no file protection (a file written with it reads back with none, and setting it is
    /// ignored), so what's on disk can only be looked at on a phone: here, that the photo is written asking for it.
    @Test func theFileIsWrittenProtectedAndTheFolderStaysOutOfBackups() throws {
        try store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))

        let folder = root.appending(path: "TryOn")
        #expect(try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(BodyPhoto.writing.contains(.completeFileProtection))
        #expect(BodyPhoto.writing.contains(.atomic))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == [
            "person.jpg", "person.revision", "person.warnings",
        ])
    }

    @Test func everySaveHasANewRevision() throws {
        let photo = TryOnFixtures.cameraJPEG(width: 1500, height: 2000)
        let first = try store.save(photo)
        #expect(store.revision == first.revision)
        #expect(UUID(uuidString: first.revision) != nil)
        #expect(store.load() == first)

        let second = try store.save(photo)

        #expect(second.revision != first.revision)
        #expect(store.revision == second.revision)
        #expect(BodyPhoto(root: root).load() == second, "read back from the files")
    }

    /// The photo and its revision are two files: saves that overlap, and loads between them, never pair one save's
    /// photo with another's revision.
    @Test func overlappingSavesNeverMixOnePhotoWithAnothersRevision() async throws {
        let photos = [
            TryOnFixtures.cameraJPEG(width: 750, height: 1000),
            TryOnFixtures.cameraJPEG(width: 780, height: 1040),
        ]
        let store = store
        let jpegs = try photos.map { try BodyPhoto.reencoded($0) }
        #expect(jpegs[0] != jpegs[1])
        var everSaved: [BodyPhoto.Kept] = []
        for _ in 0 ..< 30 {
            let (saved, loaded) = try await withThrowingTaskGroup(
                of: (BodyPhoto.Kept?, [BodyPhoto.Kept]).self
            ) { group in
                for photo in photos + photos + photos {
                    group.addTask { try (store.save(photo), []) }
                    group.addTask { (nil, (0 ..< 20).compactMap { _ in store.load() }) }
                }
                var saved: [BodyPhoto.Kept] = []
                var loaded: [BodyPhoto.Kept] = []
                for try await (kept, seen) in group {
                    saved += [kept].compactMap(\.self)
                    loaded += seen
                }
                return (saved, loaded)
            }
            everSaved += saved
            let after = try #require(store.load())
            #expect(saved.contains(after), "what's left is one save, whole")
            // A load may also see the round before's photo; every pairing it sees was saved together.
            for seen in loaded {
                #expect(everSaved.contains(seen), "a photo with another save's revision")
            }
        }
    }

    @Test func aNewPhotoClearsThePicturesKeptFromTheOldOne() throws {
        try store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))
        try FileManager.default.createDirectory(at: store.keptFolder, withIntermediateDirectories: true)
        try Data("a kept try-on".utf8).write(to: store.keptFolder.appending(path: "outfit.jpg"))

        try store.save(TryOnFixtures.cameraJPEG(width: 1200, height: 1600))

        #expect(!FileManager.default.fileExists(atPath: store.keptFolder.path))
        #expect(store.load() != nil)
    }

    @Test func deletingRemovesThePhotoItsRevisionAndTheKeptPictures() throws {
        try store.save(TryOnFixtures.cameraJPEG(width: 1500, height: 2000))
        try FileManager.default.createDirectory(at: store.keptFolder, withIntermediateDirectories: true)
        try Data("a kept try-on".utf8).write(to: store.keptFolder.appending(path: "outfit.jpg"))

        try store.delete()

        #expect(store.load() == nil)
        #expect(store.revision == nil)
        let left = try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "TryOn").path)
        #expect(left.isEmpty)
        // With nothing there, deleting again is no error.
        try store.delete()
    }

    @Test func thePhotoIsKeptWhereTheClosetExportDoesNotLook() {
        #expect(store.keptFolder.path == root.appending(path: "TryOn/kept").path)
        // The export copies the store's own files (`ClosetSnapshot`): the photo's folder is no part of the store.
        let storeFile = URL.applicationSupportDirectory.appending(path: ClosetFile.storeName)
        let live = BodyPhoto.live.keptFolder.deletingLastPathComponent()
        #expect(live.path == URL.applicationSupportDirectory.appending(path: "TryOn").path)
        #expect(!live.path.hasPrefix(storeFile.path))
    }
}
