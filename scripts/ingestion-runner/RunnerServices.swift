import FitEngine
import Foundation
import os

/// The app's own Claude and studio clients, pointed at the staging proxy the way the Simulator reaches it: no App
/// Attest, a stable install ID instead (only the staging proxy accepts that).
struct RunnerServices {
    let tagger: ClaudeTaggingService
    let studio: ProxyStudio
    let judge: StudioJudgeAgain
    /// The headers of the last studio answer: how long Google and the judge took, and the judge's tokens.
    let timings: TimingTransport

    static func live() throws -> RunnerServices {
        let consent = RunnerConsent()
        let transport = TimingTransport(path: "v1/studio")
        let access = try StagingAccess.make(installFolder: "FitMe Ingestion Runner", transport: transport)
        let client = ClaudeClient(access: ConsentGatedAccess(inner: access, consent: consent), transport: transport)
        let endpoint = StagingAccess.proxy.appending(path: "v1/studio")
        return RunnerServices(
            tagger: ClaudeTaggingService(client: client),
            studio: ProxyStudio(endpoint: endpoint, access: access, transport: transport, consent: consent),
            judge: StudioJudgeAgain(endpoint: endpoint, access: access, transport: transport),
            timings: transport
        )
    }
}

/// Running the runner with `--live` is the owner's yes to Claude and to studio photos.
struct RunnerConsent: AIConsentStoring {
    func read() -> AIConsent {
        .allowed
    }

    func write(_: AIConsent) {}

    func readChat() -> AIConsent {
        .declined
    }

    func writeChat(_: AIConsent) {}

    func readStudio() -> AIConsent {
        .allowed
    }

    func writeStudio(_: AIConsent) {}

    /// This runner sends no photo of anyone.
    func readTryOn() -> AIConsent {
        .declined
    }

    func writeTryOn(_: AIConsent) {}
}

/// Tagging's whole answer, kept so a replay can crop to the same box: `TaggedReading` drops the box and the turn.
struct SavedTagging: Codable {
    let tags: ItemTags
    let itemBox: ItemBox?
    let turn: QuarterTurn
    let neckline: Neckline

    init(_ tagged: TaggedPhoto) {
        tags = tagged.tags
        itemBox = tagged.itemBox
        turn = tagged.turn
        neckline = tagged.neckline
    }

    var tagged: TaggedPhoto {
        TaggedPhoto(tags: tags, itemBox: itemBox, turn: turn, neckline: neckline)
    }
}

/// Passes each photo to `inner` and keeps its answer, so the app's own `TaggingService.read` crops with it.
final class RecordingTagger: TaggingService {
    private let inner: any TaggingService
    private let answers = OSAllocatedUnfairLock<TaggedPhoto?>(initialState: nil)

    init(_ inner: any TaggingService) {
        self.inner = inner
    }

    var answer: TaggedPhoto? {
        answers.withLock { $0 }
    }

    func tag(jpeg: Data, listing: String?) async throws -> TaggedPhoto {
        let tagged = try await inner.tag(jpeg: jpeg, listing: listing)
        answers.withLock { $0 = tagged }
        return tagged
    }
}

/// An earlier run's answer, given again without asking Claude.
struct SavedTagger: TaggingService {
    let saved: SavedTagging

    func tag(jpeg _: Data, listing _: String?) async throws -> TaggedPhoto {
        saved.tagged
    }
}

/// The staging proxy's judge-only call: a saved drawing and the upload it was drawn from, judged again without drawing
/// anything, so a change to the judge can be measured on earlier drawings. The app never makes this call.
struct StudioJudgeAgain {
    let endpoint: URL
    let access: any ClaudeAccess
    let transport: TimingTransport

    private struct Body: Encodable {
        let judgeOnly = true
        let image: String
        let drawing: String
        let category: String?
    }

    private struct Reply: Decodable {
        let verdict: ReplyVerdict?
    }

    private struct ReplyVerdict: Decodable {
        let same: Bool
        let problems: [String]
    }

    /// The verdict, with the judge's time and tokens from the proxy's headers.
    func judge(
        upload: Data,
        drawing: Data,
        category: ItemCategory?
    ) async throws -> (verdict: StudioVerdict, timings: TimingTransport.Timings) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let body = try encoder.encode(Body(
            image: upload.base64EncodedString(),
            drawing: drawing.base64EncodedString(),
            category: category?.rawValue
        ))
        let reply = try await SignedRequest(access: access, transport: transport)
            .post(body, to: endpoint, feature: "studio", timeout: 60)
        let timings = transport.timings
        guard let verdict = try JSONDecoder().decode(Reply.self, from: reply).verdict else {
            return (.unavailable, timings)
        }
        let codes = verdict.problems.filter(StudioVerdict.problemCodes.contains)
        return (verdict.same ? .same : .different(codes), timings)
    }
}
