import Foundation
import SwiftData

enum Persistence {
    static let models: [any PersistentModel.Type] = [
        ItemRecord.self,
        CaptureDraft.self,
        StyleProfileRecord.self,
        SavedOutfit.self,
        TripRecord.self,
        WearEntry.self,
        ChatMessage.self,
    ]

    /// The on-device closet store.
    static func makeContainer() throws -> ModelContainer {
        try makeContainer(url: defaultStoreURL)
    }

    private static var defaultStoreURL: URL {
        URL.applicationSupportDirectory.appending(path: "FitMe.store")
    }

    /// A store at `url`: the default one, or (FitMe β) a closet imported from a file. Creates its folder first: on a
    /// fresh install Application Support doesn't exist yet, and Core Data logs a burst of errors while working around
    /// that.
    static func makeContainer(url: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return try ModelContainer(for: Schema(models), configurations: ModelConfiguration(url: url))
    }

    /// For tests and previews, and the swap reasons stage (`ScreenshotSwapReasons`).
    static func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(for: Schema(models), configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }
}
