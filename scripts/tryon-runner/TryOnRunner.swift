import CoreGraphics
import FitEngine
import Foundation

/// Tries outfits on photos of people through the staging proxy, with the app's own code: the photo re-encoded and
/// checked as the app does, each piece prepared as the app does, sent by the app's `ProxyTryOn`. See
/// `TryOnRunnerOptions.usage` and `make tryon-run`.
///
/// The photos, the pictures and the results stay in the output folder, which must be outside every git checkout. The
/// console and the results hold ids and measurements only: never an image, and never the install ID.
@main
enum TryOnRunner {
    /// A photo of a person as the app would keep it, or why it wouldn't.
    private struct Person {
        var jpeg: Data?
        var refusal: String?
    }

    static func main() async {
        do {
            try await run(TryOnRunnerOptions.parse(Array(CommandLine.arguments.dropFirst())))
        } catch {
            FileHandle.standardError.write(Data("TryOnRunner: \(error)\n".utf8))
            exit(1)
        }
    }

    private static func run(_ options: TryOnRunnerOptions) async throws {
        let plan = try TryOnPlan.load(options)
        let out = CheckoutGuard.resolved(options.out)

        var people: [String: Person] = [:]
        var outfits: [String: Result<[TryOnPiece], TryOnRunnerError>] = [:]
        say("Photos of people, re-encoded and checked as the app does:")
        for person in plan.runs.map(\.person) where people[person.id] == nil {
            people[person.id] = prepare(person)
        }
        say("Outfits, each piece prepared as the app does:")
        for outfit in plan.runs.map(\.outfit) where outfits[outfit.id] == nil {
            outfits[outfit.id] = prepare(outfit)
        }
        say("Runs:")
        for run in plan.runs {
            let ready = people[run.person.id]?.jpeg != nil && (try? outfits[run.outfit.id]?.get()) != nil
            say("  \(run.person.id) in \(run.outfit.id): \(ready ? "would be sent" : "not sent (see above)")")
        }
        guard plan.sends else {
            say("Dry run: nothing was sent. Add --live --max <n> to send \(plan.runs.count) runs.")
            return
        }

        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let transport = TimingTransport(path: "v1/tryon")
        let access = try StagingAccess.make(installFolder: "FitMe Try-On Runner", transport: transport)
        say("Sending \(plan.runs.count) runs through \(StagingAccess.proxy.host() ?? "the staging proxy").")
        var number = 0
        let results = await plan.outcomes { run in
            number += 1
            let name = String(format: "%02d-%@-%@", number, run.person.id, run.outfit.id)
            var result = TryOnResult(person: run.person.id, outfit: run.outfit.id, status: "notSent")
            // Each run has a revision of its own that never changes: the runner's photos are files, not the app's
            // kept photo.
            let tryOn = ProxyTryOn(
                endpoint: StagingAccess.proxy.appending(path: "v1/tryon"),
                access: access,
                transport: transport,
                consent: TryOnRunnerConsent(),
                photoRevision: { .kept(name) }
            )
            var receipt: String?
            if let jpeg = people[run.person.id]?.jpeg, let pieces = try? outfits[run.outfit.id]?.get() {
                do {
                    let request = try TryOnRequest(person: jpeg, personRevision: name, pieces: pieces)
                    (result, receipt) = await send(
                        request, with: tryOn, timings: transport, into: result, named: name, out: out
                    )
                } catch {
                    result.reason = "\(error)"
                }
            } else {
                result.reason = people[run.person.id]?.refusal ?? "a piece couldn't be prepared"
            }
            // The proxy drops its copy only once the picture and its line are on disk here.
            if record(result, in: out), let receipt {
                await tryOn.received(attempt: receipt)
            }
            return result
        }
        let summary = TryOnResult.summary(results)
        say(summary)
        try Data((summary + "\n").utf8).write(to: TryOnOutput.file("summary.txt", in: out))
        say("Wrote \(out.appending(path: TryOnResult.file).path)")
    }

    // MARK: Preparing

    private static func prepare(_ person: TryOnSet.Person) -> Person {
        do {
            let jpeg = try BodyPhoto.reencoded(Data(contentsOf: URL(fileURLWithPath: person.photo)))
            let found = try VisionBodyPhotoReader.read(jpeg)
            let size = "\(found.pixelWidth)x\(found.pixelHeight), \(jpeg.count / 1024) KB"
            let sharpness = String(format: "sharpness %.0f", found.sharpness)
            switch BodyPhotoCheck.verdict(found) {
            case let .retake(problem):
                say("  \(person.id): \(size), \(sharpness). Retake: \(problem.message)")
                return Person(refusal: "retake: \(problem)")
            case let .ok(warnings):
                let notes = warnings.isEmpty ? "ok" : "ok, with: " + warnings.map(\.message).joined(separator: "; ")
                say("  \(person.id): \(size), \(sharpness). \(notes)")
                return Person(jpeg: jpeg)
            }
        } catch {
            say("  \(person.id): can't be used (\(error))")
            return Person(refusal: "photo: \(error)")
        }
    }

    private static func prepare(_ outfit: TryOnSet.Outfit) -> Result<[TryOnPiece], TryOnRunnerError> {
        do {
            guard outfit.pieces.count <= TryOnRequest.mostPieces else {
                throw TryOnRunnerError.invalidSet("\(outfit.id) has more than \(TryOnRequest.mostPieces) pieces")
            }
            let pieces = try outfit.pieces.map { piece in
                guard let role = TryOnRole(rawValue: piece.role) else {
                    throw TryOnRunnerError.invalidSet("\(outfit.id): no role \"\(piece.role)\"")
                }
                do {
                    return try TryOnPiece.prepared(
                        from: Data(contentsOf: URL(fileURLWithPath: piece.image)),
                        role: role,
                        // Checked when the set was read (`TryOnPlan`).
                        fit: piece.fit.flatMap(Fit.init(rawValue:))
                    )
                } catch {
                    throw TryOnRunnerError.invalidSet("\(outfit.id): the \(piece.role)'s picture can't be read")
                }
            }
            let listed = pieces.map { piece in
                let fit = piece.fit.map { " (\($0.rawValue))" } ?? ""
                return "\(piece.role.rawValue)\(fit) \(piece.jpeg.count / 1024) KB"
            }.joined(separator: ", ")
            say("  \(outfit.id): \(listed)")
            return .success(pieces)
        } catch let error as TryOnRunnerError {
            say("  \(outfit.id): \(error)")
            return .failure(error)
        } catch {
            return .failure(.invalidSet("\(outfit.id): \(error)"))
        }
    }

    // MARK: Sending

    /// Asks for the try-on, again with the same attempt while the proxy says it's still being made (or the
    /// connection dropped), so one run draws one picture at most.
    private static func send(
        _ request: TryOnRequest,
        with tryOn: ProxyTryOn,
        timings: TimingTransport,
        into start: TryOnResult,
        named name: String,
        out: URL
    ) async -> (result: TryOnResult, receipt: String?) {
        var result = start
        var receipt: String?
        let attempt = TryOnAttempt(for: request)
        let began = Date()
        timings.reset()
        while true {
            result.asks += 1
            do {
                let picture = try await tryOn.render(attempt)
                result.problems = picture.problems
                result.findings = picture.findings.map {
                    TryOnResult.Finding(problem: $0.problem.rawValue, piece: $0.piece)
                }
                result.remaining = picture.remaining
                // PNG starts with 0x89; anything else Google draws is a JPEG.
                let file = name + (picture.image.first == 0x89 ? ".png" : ".jpg")
                do {
                    try picture.image.write(to: TryOnOutput.file(file, in: out))
                    result.status = "shown"
                    result.picture = file
                    receipt = attempt.id
                } catch {
                    // No receipt: the proxy keeps its copy of a picture this run couldn't.
                    result.status = "writeFailed"
                    result.reason = "\(error)"
                }
                measure(picture.image, against: request.person, into: &result)
            } catch TryOnError.stillMaking where result.asks < 8 {
                try? await Task.sleep(for: .seconds(5))
                continue
            } catch TryOnError.noConnection where result.asks < 3 {
                continue
            } catch let error as TryOnError {
                (result.status, result.remaining) = describe(error)
            } catch {
                result.status = "failed"
                result.reason = "\(type(of: error))"
            }
            break
        }
        result.seconds = Date().timeIntervalSince(began)
        let measured = timings.timings
        result.drawMilliseconds = measured.drawMilliseconds
        result.judgeMilliseconds = measured.judgeMilliseconds
        result.judgeTokens = measured.judgeTokens
        return (result, receipt)
    }

    private static func describe(_ error: TryOnError) -> (status: String, remaining: Int?) {
        switch error {
        case let .rejected(_, _, remaining): ("rejected", remaining)
        case let .unchecked(remaining): ("unchecked", remaining)
        case .noPicture: ("noPicture", nil)
        case .monthUsed: ("monthUsed", nil)
        case .busyToday: ("busyToday", nil)
        case .stillMaking: ("stillMaking", nil)
        case .gone: ("gone", nil)
        case .noConnection: ("noConnection", nil)
        case .unreadable: ("unreadable", nil)
        case .photoLocked: ("photoLocked", nil)
        case .consentNeeded: ("consentNeeded", nil)
        case .photoChanged: ("photoChanged", nil)
        case .paused: ("paused", nil)
        case .unavailable: ("unavailable", nil)
        case let .failed(status, type): ("failed \(status) \(type ?? "")", nil)
        }
    }

    /// Both pictures' sizes, and how much the background changed between them.
    private static func measure(_ picture: Data, against person: Data, into result: inout TryOnResult) {
        do {
            let photo = try ImagePipeline.decode(person)
            let drawn = try ImagePipeline.decode(picture)
            (result.photoWidth, result.photoHeight) = (photo.width, photo.height)
            (result.pictureWidth, result.pictureHeight) = (drawn.width, drawn.height)
            guard let inPhoto = try PersonMask.mask(of: photo, width: photo.width, height: photo.height),
                  let inPicture = try PersonMask.mask(of: drawn, width: photo.width, height: photo.height),
                  let score = BackgroundScore.compare(
                      photo: photo,
                      picture: drawn,
                      personInPhoto: inPhoto,
                      personInPicture: inPicture
                  )
            else { return }
            result.backgroundScore = score.score
            result.backgroundPixels = score.pixels
        } catch {
            say("  background score not measured (\(type(of: error)))")
        }
    }

    /// Appended run by run: a run stopped half-way keeps what it paid for. Whether the line was written.
    private static func record(_ result: TryOnResult, in out: URL) -> Bool {
        say("  \(result.person) in \(result.outfit): \(result.status)")
        do {
            let line = try Data((result.line() + "\n").utf8)
            let file = try TryOnOutput.file(TryOnResult.file, in: out)
            if let handle = try? FileHandle(forWritingTo: file) {
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } else {
                try line.write(to: file)
            }
            return true
        } catch {
            say("  couldn't write the result (\(error))")
            return false
        }
    }

    private static func say(_ line: String) {
        print(line)
    }
}

/// Running the runner with `--live` is the owner's yes to Claude and to try-on, for the photos in his set file.
struct TryOnRunnerConsent: AIConsentStoring {
    func read() -> AIConsent {
        .allowed
    }

    func write(_: AIConsent) {}

    func readChat() -> AIConsent {
        .declined
    }

    func writeChat(_: AIConsent) {}

    func readStudio() -> AIConsent {
        .declined
    }

    func writeStudio(_: AIConsent) {}

    func readTryOn() -> AIConsent {
        .allowed
    }

    func writeTryOn(_: AIConsent) {}
}
