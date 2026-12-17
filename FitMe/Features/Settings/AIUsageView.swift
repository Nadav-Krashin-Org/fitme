import SwiftUI

/// "Your AI this month": each monthly allowance on this phone, with what's used and left. Read once, when the screen
/// opens; never on a timer.
struct AIUsageView: View {
    @State private var model: AIUsageModel
    /// Moved on once, at the month's turn, so numbers that became last month's aren't left on screen.
    @State private var now = Date.now

    init(model: AIUsageModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Form {
            Group {
                Section {} header: {
                    Text("Usage on this device")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkMuted)
                        .textCase(nil)
                }
                content(model.shown(at: now))
            }
            .editorialRow()
        }
        .editorialCanvas()
        .navigationTitle("Your AI this month")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.load()
            now = .now
        }
        .task(id: model.expiry) {
            guard let expiry = model.expiry else { return }
            let wait = expiry.timeIntervalSinceNow
            if wait > 0 {
                guard await (try? Task.sleep(for: .seconds(wait))) != nil else { return }
            }
            now = .now
        }
    }

    @ViewBuilder
    private func content(_ shown: AIUsageModel.Shown) -> some View {
        switch shown {
        case .aiOff:
            Section {
                Text("AI is off, so nothing is used. Turn on Use AI in AI and privacy to see this month's allowances.")
            }
        case .checking:
            Section {
                ProgressView("Checking…")
                    .frame(maxWidth: .infinity)
            }
        case let .numbers(snapshot, lastChecked):
            numbers(snapshot, lastChecked: lastChecked)
        case .newMonth:
            Section {
                Text("A new month has started and every allowance has reset. Open this page again to see them.")
            }
        case .offline:
            Section {
                Text("Shown once you're online.")
                    .foregroundStyle(Theme.inkMuted)
                // Nothing looks again by itself when the phone gets back online (and a slow answer lands here too).
                tryAgain
            }
        case .couldNotCheck:
            Section {
                Text("Couldn't check just now.")
                    .foregroundStyle(Theme.inkMuted)
                tryAgain
            }
        }
    }

    /// One more check, when the person asks: nothing tries again by itself.
    private var tryAgain: some View {
        Button("Try again") {
            Task {
                await model.load()
                now = .now
            }
        }
    }

    private func numbers(_ snapshot: AIUsageSnapshot, lastChecked: Date?) -> some View {
        Section {
            ForEach(model.rows(snapshot)) { row in
                UsageRow(row: row, refusals: row.feature == .tryon ? snapshot.refusals.line : nil)
            }
        } header: {
            if let lastChecked {
                VStack(alignment: .leading, spacing: 6) {
                    Text(AIUsageModel.lastCheckedLine(lastChecked))
                    tryAgain
                        .font(.subheadline)
                }
                .textCase(nil)
            }
        } footer: {
            Text(AIUsageModel.resetLine(snapshot.resetsAt))
        }
    }
}

/// One allowance: what it's for, used of allowed, a bar, and what's left. Terracotta only under a tenth left, and
/// then the words say so too.
private struct UsageRow: View {
    let row: AIUsageModel.Row
    let refusals: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.feature.title)
            ProgressView(value: row.count.fraction)
                .tint(row.count.isLow ? Theme.terracotta : Theme.sageInk)
            HStack {
                Text(row.count.usedLine)
                Spacer()
                Text(row.count.isLow ? "Only \(row.count.leftLine)" : row.count.leftLine)
                    .foregroundStyle(row.count.isLow ? Theme.terracotta : Theme.inkMuted)
            }
            .font(.footnote)
            .foregroundStyle(Theme.inkMuted)
            if let refusals {
                Text(refusals)
                    .font(.footnote)
                    .foregroundStyle(Theme.inkMuted)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.feature.title)
        .accessibilityValue(
            [row.count.usedLine, row.count.leftLine, refusals].compactMap(\.self)
                .joined(separator: ", ")
        )
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        AIUsageView(model: AIUsageModel(
            source: AIUsageSource(
                reader: PreviewAIUsage(),
                cache: UserDefaultsAIUsageCache(suiteName: "AIUsagePreview"),
                device: { nil },
                // A literal URL; cannot fail.
                proxy: URL(string: "https://proxy.preview")!
            ),
            consent: PreviewConsent(),
            showsTryOn: true
        ))
    }
}
#endif
