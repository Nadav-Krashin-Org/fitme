import Foundation
import SwiftData

/// The deployment environment this build belongs to, fixed at compile time by the build configuration.
///
/// Debug and Staging builds define `STAGING`; Release builds don't. Apart from the `DemoData` folder and the
/// one place that shows its settings section, this is the only code that reads that condition.
enum AppEnvironment: String, Sendable {
    case staging
    case production

    #if STAGING
    static let current = AppEnvironment.staging
    #else
    static let current = AppEnvironment.production
    #endif

    var displayName: String {
        switch self {
        case .staging: "Staging"
        case .production: "Production"
        }
    }

    /// The closet store the app opens at launch. FitMe β opens the closet imported from a file once one is (see
    /// `ClosetImport`), except in screenshot mode, which always uses the default store and fills it with the demo
    /// closet, or a store in memory with `-FitMeSwapReasons`. Release opens the default store, as it always has.
    static func makeContainer(arguments: [String] = ProcessInfo.processInfo.arguments) throws -> ModelContainer {
        #if STAGING
        // The swap reasons stage sends a piece to the laundry and turns an outfit down: in a store that ends with
        // the run, so a launch without it finds neither, and the profile has no dislike nobody made.
        if ScreenshotSwapReasons.isActive(in: arguments) {
            return try Persistence.makeInMemoryContainer()
        }
        if ScreenshotStage.isActive {
            return try Persistence.makeContainer()
        }
        return try ClosetImport.live.openStore()
        #else
        return try Persistence.makeContainer()
        #endif
    }

    /// App Store screenshot mode (`-FitMeScreenshots`, Staging only; see `ScreenshotStage`): loads the demo closet
    /// and a packed sample trip, and returns services with steady weather and an empty calendar. Release builds
    /// return `dependencies` unchanged.
    @MainActor
    static func stagingScreenshots(_ dependencies: AppDependencies, container: ModelContainer) -> AppDependencies {
        #if STAGING
        guard ScreenshotStage.isActive else { return dependencies }
        ScreenshotStage.loadCloset(into: container.mainContext)
        Task { await ScreenshotStage.packSampleTrip(into: container.mainContext) }
        let stage = ScreenshotStage.dependencies(dependencies)
        // "Not for today" on show (`-FitMeSwapReasons`): a piece in the laundry and an outfit turned down, chosen
        // from the first card the stage's weather gives.
        if ScreenshotSwapReasons.isActive() {
            let units = TemperatureUnitModel(store: stage.temperatureUnits, locale: .current)
            let today = stage.makeTodayModel(anchor: nil, units: units)
            Task { await ScreenshotSwapReasons.stage(into: container.mainContext, today: today) }
        }
        return stage
        #else
        return dependencies
        #endif
    }

    /// Whether this build shows try-on at all: FitMe β only, until the owner says it may reach the App Store. The
    /// production proxy answers 404 on its routes either way.
    static var offersTryOn: Bool {
        #if STAGING
        true
        #else
        false
        #endif
    }

    /// Whether this run is the app hosting unit tests: then nothing is sent at launch. The test host opens the
    /// Simulator's own store, where photos may be waiting and studio photos allowed, and would send them for real.
    static var isHostingTests: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    /// FitMe's Claude proxy for this build (`FITME_PROXY_URL` in project.yml), or nil when none is configured yet.
    static var proxyURL: URL? {
        guard let text = Bundle.main.infoDictionary?["FitMeProxyURL"] as? String, !text.isEmpty else { return nil }
        return URL(string: text)
    }

    /// "0.1.0 (42)": marketing version and CI build number.
    static var versionDescription: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
