import Foundation
import os
import Photos

/// Adds a picture to the photo library: "Save to Photos" on a try-on's picture.
protocol PhotoSaving: Sendable {
    /// Asks iOS for leave to add photos, the first time; after that it answers from Settings. Adding only: FitMe
    /// never sees the photos already there.
    func mayAdd() async -> Bool
    /// Adds the picture as it is, bytes and all: a JPEG or a PNG, as the try-on's reply brought it.
    func save(_ picture: Data) async throws
}

/// The phone's own photo library.
struct PhotoLibrarySaver: PhotoSaving {
    func mayAdd() async -> Bool {
        switch await PHPhotoLibrary.requestAuthorization(for: .addOnly) {
        case .authorized, .limited: true
        case .denied, .restricted, .notDetermined: false
        @unknown default: false
        }
    }

    func save(_ picture: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: picture, options: nil)
        }
    }
}

#if DEBUG
/// A photo library for tests and previews: answers as it's told, and remembers what was saved.
final class FakePhotoSaver: PhotoSaving {
    struct Failed: Error {}

    private let allows: Bool
    private let fails: Bool
    private let beforeSaving: @Sendable () async -> Void
    private let state = OSAllocatedUnfairLock(initialState: [Data]())

    /// `beforeSaving` runs inside each save, before it's done: a test can hold a save there.
    init(allows: Bool = true, fails: Bool = false, beforeSaving: @escaping @Sendable () async -> Void = {}) {
        self.allows = allows
        self.fails = fails
        self.beforeSaving = beforeSaving
    }

    /// Every picture saved, in order.
    var saved: [Data] {
        state.withLock { $0 }
    }

    func mayAdd() async -> Bool {
        allows
    }

    func save(_ picture: Data) async throws {
        await beforeSaving()
        if fails {
            throw Failed()
        }
        state.withLock { $0.append(picture) }
    }
}
#endif
