import Foundation
import os

/// How the Mac runners reach the staging proxy, the way the Simulator does: no App Attest, a stable install ID
/// instead (only the staging proxy accepts that). Shared by the ingestion runner and the try-on runner.
enum StagingAccess {
    /// Statically valid literal; cannot fail.
    static let proxy = URL(string: "https://fitme-claude-proxy-staging.krashin23.workers.dev")!

    /// The app's own proxy access, with the install ID kept in `installFolder` (a folder of Application Support), so
    /// each runner's runs count against one staging allowance of its own.
    static func make(installFolder: String, transport: any HTTPTransport) throws -> ProxyAccess {
        let secrets = InMemorySecretStore()
        try secrets.write(installID(in: installFolder), for: .installID)
        return ProxyAccess(base: proxy, attest: NoAppAttest(), secrets: secrets, transport: transport)
    }

    /// Kept outside the checkout, and never printed: it is all the staging proxy knows a runner by.
    private static func installID(in installFolder: String) throws -> String {
        let folder = try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: installFolder)
        let file = folder.appending(path: "install-id")
        if let stored = try? String(contentsOf: file, encoding: .utf8), UUID(uuidString: stored) != nil {
            return stored
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = UUID().uuidString
        try id.write(to: file, atomically: true, encoding: .utf8)
        return id
    }
}

/// A Mac has no App Attest for a command-line tool: requests carry the install ID, as from the Simulator.
struct NoAppAttest: AppAttesting {
    struct Unsupported: Error {}

    var isSupported: Bool {
        false
    }

    func generateKey() async throws -> String {
        throw Unsupported()
    }

    func attestKey(_: String, clientDataHash _: Data) async throws -> Data {
        throw Unsupported()
    }

    func generateAssertion(_: String, clientDataHash _: Data) async throws -> Data {
        throw Unsupported()
    }
}

/// `URLSession`, keeping the proxy's timing headers from the last answer to `path` (never its body).
final class TimingTransport: HTTPTransport {
    struct Timings: Codable {
        /// Google's drawing, from the request's start, in milliseconds.
        var drawMilliseconds: Double?
        var judgeMilliseconds: Double?
        var judgeTokens: Int?
    }

    /// The end of the path whose answers are timed: "v1/studio" or "v1/tryon".
    private let path: String
    private let last = OSAllocatedUnfairLock(initialState: Timings())

    init(path: String) {
        self.path = path
    }

    var timings: Timings {
        last.withLock { $0 }
    }

    /// Forgets the last answer's timings: before a send, so one that gets no answer doesn't show the one before's.
    func reset() {
        last.withLock { $0 = Timings() }
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let (data, response) = try await URLSession.shared.data(for: request)
        if request.url?.path.hasSuffix(path) == true, let http = response as? HTTPURLResponse {
            let header = { (name: String) in http.value(forHTTPHeaderField: name) }
            let timings = Timings(
                drawMilliseconds: header("x-fitme-draw-ms").flatMap(Double.init),
                judgeMilliseconds: header("x-fitme-judge-ms").flatMap(Double.init),
                judgeTokens: header("x-fitme-judge-tokens").flatMap(Int.init)
            )
            last.withLock { $0 = timings }
        }
        return (data, response)
    }
}
