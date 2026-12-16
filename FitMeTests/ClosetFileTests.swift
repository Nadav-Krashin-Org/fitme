import AppleArchive
import FitEngine
import Foundation
import SwiftData
import System
import Testing
@testable import FitMe

@MainActor
struct ClosetFileTests {
    // MARK: Round trip

    @Test func exportThenImportCarriesEveryModelAndEveryPhoto() async throws {
        let fixture = try ClosetFileFixture()
        defer { fixture.remove() }
        let (_, file) = try await fixture.export()
        #expect(file.lastPathComponent.hasSuffix(".fitmecloset"))

        // Unpacked as it is, before the import takes the drafts out: the file carries them too.
        let unpacked = fixture.folder.appending(path: "unpacked")
        let manifest = try ClosetImportReader.unpack(file, into: unpacked)
        #expect(manifest.formatVersion == ClosetFile.formatVersion)
        // The photos really were outside the database file, in Core Data's hidden folder.
        #expect(manifest.files.contains { $0.path.hasPrefix(".") && $0.size == 300_000 })
        let copy = try Persistence.makeContainer(url: unpacked.appending(path: "store/FitMe.store"))
        let draft = try #require(copy.mainContext.fetch(FetchDescriptor<CaptureDraft>()).first)
        #expect(draft.originalImage == ClosetFileFixture.photo(6))
        #expect(draft.photo == ClosetFileFixture.photo(7))

        let imports = ClosetImport(root: fixture.folder.appending(path: "beta"))
        try imports.confirm(imports.prepare(file, appVersion: "0.9.4"))
        let imported = try imports.openStore()
        let context = imported.mainContext

        let item = try #require(context.fetch(FetchDescriptor<ItemRecord>()).first)
        #expect(item.name == "Renamed tee")
        #expect(item.photo == ClosetFileFixture.photo(1))
        #expect(item.cutout == ClosetFileFixture.photo(2))
        #expect(item.originalCutout == ClosetFileFixture.photo(3))
        #expect(item.studioCutout == ClosetFileFixture.photo(4))
        #expect(item.studioSource == ClosetFileFixture.photo(5))
        #expect(item.backPhoto == ClosetFileFixture.photo(12))
        #expect(item.backPhotoRevision == "the back photo")
        #expect(item.backReading == BackLook(pattern: .graphic, isStatement: true))
        #expect(item.ownerBackLook == BackLook(pattern: .stripe, isStatement: false))
        #expect(item.item.backLook == BackLook(pattern: .stripe, isStatement: false))
        #expect(item.ownerColors == ClosetFileFixture.ownerColors)
        #expect(item.ownerSleeve == .long)
        #expect(item.item.sleeve == .long)
        #expect(try context.fetchCount(FetchDescriptor<StyleProfileRecord>()) == 1)
        #expect(try context.fetch(FetchDescriptor<SavedOutfit>()).map(\.itemIDs) == [["tee"]])
        #expect(try context.fetch(FetchDescriptor<TripRecord>()).map(\.details.stops.count) == [1])
        let wear = try #require(context.fetch(FetchDescriptor<WearEntry>()).first)
        #expect(wear.photo == ClosetFileFixture.photo(8))
        let message = try #require(context.fetch(FetchDescriptor<ChatMessage>()).first)
        #expect(message.text == "What goes with these?")
        #expect(message.photos == [
            ClosetFileFixture.photo(9),
            ClosetFileFixture.photo(10),
            ClosetFileFixture.photo(11),
        ])
        #expect(try context.fetchCount(FetchDescriptor<CaptureDraft>()) == 0)
    }

    @Test func theFileIsRemovedWhenTheShareSheetCloses() async throws {
        let fixture = try ClosetFileFixture()
        defer { fixture.remove() }
        let (model, file) = try await fixture.export()
        #expect(FileManager.default.fileExists(atPath: file.path))
        // Only the file is left while it's shared: the snapshot it was packed from is gone already.
        let made = try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)
        #expect(made == [file.lastPathComponent])

        model.finishSharing()

        #expect(!FileManager.default.fileExists(atPath: file.deletingLastPathComponent().path))
        #expect(model.state == .idle)
    }

    @Test func aNewExportClearsWhatAKilledOneLeft() async throws {
        let fixture = try ClosetFileFixture()
        defer { fixture.remove() }
        let leftover = fixture.folder.appending(path: "export/killed")
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data("half a file".utf8).write(to: leftover.appending(path: "FitMe closet.fitmecloset"))

        _ = try await fixture.export()

        #expect(!FileManager.default.fileExists(atPath: leftover.path))
    }

    @Test func anExportThatCantWriteSaysSo() async throws {
        let fixture = try ClosetFileFixture()
        defer { fixture.remove() }
        // A file where the work folder should be: nothing can be made in it.
        let blocked = fixture.folder.appending(path: "blocked")
        try Data().write(to: blocked)
        let model = ClosetExportModel(container: fixture.container, workFolder: blocked.appending(path: "export"))

        await model.export()

        #expect(model.state == .failed("Couldn't make the file. Your iPhone may be out of space."))
    }

    // MARK: Refused files

    @Test func aFileThatIsntAClosetIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = place.folder.appending(path: "photo.fitmecloset")
        try Data("not an archive at all".utf8).write(to: file)

        #expect(throws: ClosetImportReader.ReadError.unreadable) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
    }

    @Test func aTruncatedFileIsRefused() async throws {
        let fixture = try ClosetFileFixture()
        defer { fixture.remove() }
        let (_, file) = try await fixture.export()
        let whole = try Data(contentsOf: file)
        try whole.prefix(whole.count / 2).write(to: file)
        let place = try ImportPlace()
        defer { place.remove() }

        #expect(throws: ClosetImportReader.ReadError.unreadable) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
    }

    @Test func aFileMissingAPhotoIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4), (".FitMe_SUPPORT/_EXTERNAL_DATA/photo", 3)]),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
        ])

        #expect(throws: ClosetImportReader.ReadError.doesNotMatchManifest) {
            try place.imports.prepare(file, appVersion: "1")
        }
        try place.expectUntouched()
    }

    @Test func aFileWithAnEntryOutsideItsFolderIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
            .file("store/../../escaped", Data("x".utf8)),
        ])

        // Apple Archive's decoder refuses the path before FitMe's own check sees it (`pathsThatLeaveTheFolder`).
        #expect(throws: ClosetImportReader.ReadError.self) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
        #expect(!FileManager.default.fileExists(atPath: place.folder.appending(path: "escaped").path))
    }

    @Test func aFileWithAnAbsolutePathIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .file("/store/FitMe.store", Data("data".utf8)),
        ])

        #expect(throws: ClosetImportReader.ReadError.self) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
    }

    @Test(arguments: ["../escaped", "store/../../escaped", "/store/FitMe.store", "store//FitMe.store", "./store", ""])
    func pathsThatLeaveTheFolder(_ path: String) {
        #expect(!ClosetImportReader.staysInside(path))
    }

    @Test(arguments: ["manifest.json", "store", "store/FitMe.store", "store/.FitMe_SUPPORT/_EXTERNAL_DATA/A1"])
    func pathsThatStayInside(_ path: String) {
        #expect(ClosetImportReader.staysInside(path))
    }

    @Test func aFileWithALinkIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .folder("store"),
            .link("store/FitMe.store", to: "/etc/hosts"),
        ])

        #expect(throws: ClosetImportReader.ReadError.unexpectedEntry("store/FitMe.store")) {
            try place.imports.prepare(file, appVersion: "1")
        }
        try place.expectUntouched()
    }

    @Test func aFileWithTheSamePathTwiceIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
            .file("store/FitMe.store", Data("evil".utf8)),
        ])

        #expect(throws: ClosetImportReader.ReadError.unexpectedEntry("store/FitMe.store")) {
            try place.imports.prepare(file, appVersion: "1")
        }
        try place.expectUntouched()
    }

    @Test func aFileWithSomethingTheManifestDoesntNameIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
            .file("store/extra", Data("x".utf8)),
        ])

        #expect(throws: ClosetImportReader.ReadError.doesNotMatchManifest) {
            try place.imports.prepare(file, appVersion: "1")
        }
        try place.expectUntouched()
    }

    @Test func aFileClaimingMoreThanAnyClosetIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)]),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
            // AppleArchive refuses to write or read a size from 2^56 on, so 2^48 is about the most a file can claim.
            .claimedFile("store/huge", size: 1 << 48),
        ])

        #expect(throws: ClosetImportReader.ReadError.tooLarge) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
    }

    @Test func aFileWithMoreEntriesThanAnyClosetIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let folders = (0 ... ClosetImportReader.maximumEntries).map { ImportPlace.Entry.folder("store/\($0)") }
        let file = try place.archive([.manifest(files: []), .folder("store")] + folders)

        #expect(throws: ClosetImportReader.ReadError.tooLarge) { try place.imports.prepare(file, appVersion: "1") }
        try place.expectUntouched()
    }

    @Test func aFileWithAnUnknownFormatVersionIsRefused() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)], formatVersion: 2),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
        ])

        #expect(throws: ClosetImportReader.ReadError.unknownFormat(2)) {
            try place.imports.prepare(file, appVersion: "1")
        }
        try place.expectUntouched()
    }

    @Test func aStoreThatWontOpenFromANewerAppSaysToUpdate() throws {
        let place = try ImportPlace()
        defer { place.remove() }
        let file = try place.archive([
            .manifest(files: [("FitMe.store", 4)], appVersion: "2.0.0"),
            .folder("store"),
            .file("store/FitMe.store", Data("data".utf8)),
        ])

        #expect(throws: ClosetImport.ImportError.newerApp) { try place.imports.prepare(file, appVersion: "0.9.4") }
        #expect(throws: ClosetImport.ImportError.couldNotOpen) { try place.imports.prepare(file, appVersion: "2.0.1") }
        try place.expectUntouched()
        #expect(ClosetImportModel.message(for: ClosetImport.ImportError.newerApp)
            == "This file was made by a newer FitMe. Update FitMe β first.")
    }
}

/// FitMe β's Application Support in a temporary folder, with a closet in its default store, and archives made
/// entry by entry, to build files FitMe itself would never write.
@MainActor
struct ImportPlace {
    enum Entry {
        case manifest(files: [(String, Int64)], formatVersion: Int = ClosetFile.formatVersion, appVersion: String = "1")
        case folder(String)
        case file(String, Data)
        case link(String, to: String)
        /// A file whose header claims `size` bytes; none follow.
        case claimedFile(String, size: UInt64)
    }

    let folder: URL
    let imports: ClosetImport
    private let closetBefore: [String]

    init() throws {
        folder = URL.temporaryDirectory.appending(path: "ImportPlace-\(UUID().uuidString)")
        imports = ClosetImport(root: folder.appending(path: "support"))
        let container = try Persistence.makeContainer(url: imports.defaultStore)
        let tee = Item(id: "kept", name: "Kept", category: .top, colors: [], formality: 2, warmth: 1)
        container.mainContext.insert(ItemRecord(item: tee))
        try container.mainContext.save()
        closetBefore = try Self.names(in: container)
    }

    func remove() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// The closet is as it was, nothing is pending, and nothing of the file was kept.
    func expectUntouched() throws {
        // Looked at before the store is opened: opening it removes unused imports itself.
        let left = (try? FileManager.default.contentsOfDirectory(atPath: imports.importsFolder.path)) ?? []
        #expect(left.isEmpty)
        #expect(imports.pending() == nil)
        let container = try imports.openStore()
        #expect(try Self.names(in: container) == closetBefore)
    }

    private static func names(in container: ModelContainer) throws -> [String] {
        try container.mainContext.fetch(FetchDescriptor<ItemRecord>()).map(\.name).sorted()
    }

    func archive(_ entries: [Entry]) throws -> URL {
        let file = folder.appending(path: "\(UUID().uuidString).fitmecloset")
        let fileStream = try #require(ArchiveByteStream.fileStream(
            path: FilePath(file.path),
            mode: .writeOnly,
            options: [.create, .truncate],
            permissions: FilePermissions(rawValue: 0o644)
        ))
        let compressed = try #require(ArchiveByteStream.compressionStream(using: .lzfse, writingTo: fileStream))
        let archive = try #require(ArchiveStream.encodeStream(writingTo: compressed))
        for entry in entries {
            switch entry {
            case let .manifest(files, formatVersion, appVersion):
                var manifest = ClosetFileManifest.thisApp(createdAt: ClosetFileFixture.now)
                manifest.formatVersion = formatVersion
                manifest.appVersion = appVersion
                manifest.files = files.map { .init(path: $0.0, size: $0.1) }
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                try write(encoder.encode(manifest), at: ClosetFile.manifestName, to: archive)
            case let .folder(path):
                try archive.writeHeader(ClosetArchiveWriter.header(path: path, fileSize: nil))
            case let .file(path, data):
                try write(data, at: path, to: archive)
            case let .claimedFile(path, size):
                let header = ArchiveHeader()
                header.append(.uint(
                    key: ArchiveHeader.FieldKey("TYP"),
                    value: UInt64(ArchiveHeader.EntryType.regularFile.rawValue)
                ))
                header.append(.string(key: ArchiveHeader.FieldKey("PAT"), value: path))
                header.append(.blob(key: ClosetArchiveWriter.dataKey, size: size))
                try archive.writeHeader(header)
                // The data never comes; closing says so, and the reader must stop before it gets that far.
                try? archive.close()
                try compressed.close()
                try fileStream.close()
                return file
            case let .link(path, target):
                let header = ArchiveHeader()
                header.append(.uint(
                    key: ArchiveHeader.FieldKey("TYP"),
                    value: UInt64(ArchiveHeader.EntryType.link.rawValue)
                ))
                header.append(.string(key: ArchiveHeader.FieldKey("PAT"), value: path))
                header.append(.string(key: ArchiveHeader.FieldKey("LNK"), value: target))
                try archive.writeHeader(header)
            }
        }
        try archive.close()
        try compressed.close()
        try fileStream.close()
        return file
    }

    private func write(_ data: Data, at path: String, to archive: ArchiveStream) throws {
        try archive.writeHeader(ClosetArchiveWriter.header(path: path, fileSize: data.count))
        try data.withUnsafeBytes { try archive.writeBlob(key: ClosetArchiveWriter.dataKey, from: $0) }
    }
}
