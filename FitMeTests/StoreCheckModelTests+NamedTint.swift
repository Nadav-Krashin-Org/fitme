import FitEngine
import Foundation
import Testing
@testable import FitMe

/// A piece measured just on the grey side of olive is judged as olive when the name filled in by hand says so,
/// as it is when Claude reads the name.
extension StoreCheckModelTests {
    @Test func aPieceNamedOliveByHandIsJudgedAsOlive() async throws {
        let check = model(
            processor: FakePhotoProcessor(colors: [ItemColor(hex: "#403F2D")]),
            tagger: FakeTagger(error: ClaudeError.consentNeeded)
        )
        await check.check(load(photo), closet: closet)
        check.fillIn()
        var piece = try #require(check.blankPiece)
        piece.category = .top
        piece.name = "Olive camp-collar shirt"

        await check.judgeFilledIn(piece, closet: closet)

        #expect(check.piece?.colors.map(\.displayFamily) == [.olive])
    }
}
