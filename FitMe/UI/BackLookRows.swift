import FitEngine
import SwiftUI

/// How a piece's back looks, for the item screen's rows: what outfits count it as, whose word that is, and what
/// the rows do. The look is the record's own, not part of the screen's copy of the piece: a reading can land while
/// the screen is open, and saving the copy on leaving must not write over it.
struct BackLookEdit {
    /// What the rows offer below the pattern and the statement.
    enum Offer {
        /// Have the photo read: it isn't yet.
        case read
        /// Go back from the owner's word to what was read.
        case usePhotoReading
    }

    /// What the back counts as: the owner's word, else the photo's reading. Nil while it's neither read nor said.
    var look: BackLook?
    /// The look is the owner's, not the reading.
    var isOwners: Bool
    /// The photo has been read, whether or not the owner's word is over the reading.
    var hasReading: Bool
    var isReading: Bool
    /// Why the photo isn't read, when a reading was tried.
    var problem: String?
    var set: (BackLook) -> Void
    var usePhotoReading: () -> Void
    var read: () -> Void

    /// "Use the photo's reading" only when there is one to go back to. Without one the photo can still be read,
    /// also once the owner has said how the back looks: his word stays over the reading when it lands.
    var offer: Offer? {
        if !hasReading {
            return .read
        }
        return isOwners ? .usePhotoReading : nil
    }
}

@MainActor
extension BackLookEdit {
    /// Nil for a piece with no back photo, or whose back outfits don't count: a bag's is only shown.
    init?(record: ItemRecord, reader: BackPhotoReader) {
        guard record.backPhoto != nil, record.category.isSeenFromBehind else { return nil }
        self.init(
            look: record.backLook,
            isOwners: record.ownerBackLook != nil,
            hasReading: record.backReading != nil,
            isReading: reader.isReading(record),
            problem: reader.problem(for: record),
            set: { record.ownerBackLook = $0 },
            usePhotoReading: { record.ownerBackLook = nil },
            read: { reader.read(record) }
        )
    }
}

/// The "Look" section's rows for a piece with a back photo: the back's pattern and whether it's a statement, read
/// from the photo and the owner's to correct, as the front's are above them.
struct BackLookRows: View {
    let edit: BackLookEdit
    /// The piece as edited. Until its back is read or described it counts by its front from both sides, so the
    /// first of the two rows the owner sets starts the other from the front's.
    let front: Item

    var body: some View {
        Picker("Back pattern", selection: pattern) {
            if edit.look == nil {
                Text("Not read yet").tag(ItemPattern?.none)
            }
            ForEach(ItemPattern.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
        }
        Toggle(isOn: isStatement) {
            Text("Statement back")
            Text("The back draws the eye on its own: a large print or lettering.")
        }
        switch edit.offer {
        case .read: notRead
        case .usePhotoReading: usePhotoReading
        case nil: EmptyView()
        }
    }

    private var notRead: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Back not read yet")
            if edit.isReading {
                ProgressView("Reading the back…")
            } else {
                Button("Read the back", action: edit.read)
                    .buttonStyle(.pill(.quiet))
            }
            Text(edit.problem ?? Self.notReadNote(isOwners: edit.isOwners))
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    static func notReadNote(isOwners: Bool) -> String {
        isOwners
            ? "Outfits go by what you set here."
            : "Until it's read, outfits count the back as they do the front."
    }

    private var usePhotoReading: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Use the photo's reading", action: edit.usePhotoReading)
                .buttonStyle(.pill(.quiet))
            Text("Goes back to what Claude read from the back photo.")
                .font(.footnote)
                .foregroundStyle(Theme.inkMuted)
        }
    }

    private var pattern: Binding<ItemPattern?> {
        Binding(
            get: { edit.look?.pattern },
            set: { chosen in
                guard let chosen else { return }
                edit.set(BackLook(pattern: chosen, isStatement: edit.look?.isStatement ?? front.isStatement))
            }
        )
    }

    private var isStatement: Binding<Bool> {
        Binding(
            get: { edit.look?.isStatement ?? front.isStatement },
            set: { edit.set(BackLook(pattern: edit.look?.pattern ?? front.pattern, isStatement: $0)) }
        )
    }
}
