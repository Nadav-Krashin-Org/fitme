import SwiftUI

struct SettingsView: View {
    @Environment(\.dependencies) private var dependencies
    @Environment(AIConsentModel.self) private var consent
    @Environment(\.modelContext) private var modelContext
    @State private var model: SettingsModel?
    @State private var export: ClosetExportModel?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    YourStyleSection()
                    TemperatureFeelSection()
                    Section {
                        NavigationLink {
                            AISettingsView(settings: model)
                        } label: {
                            LabeledContent("AI and privacy", value: consent.isAllowed ? "On" : "Off")
                        }
                    }
                    if let export, model?.showsExport == true {
                        ClosetExportSection(model: export)
                    }
                    #if STAGING
                    DemoClosetSection()
                    #endif
                    Section("About") {
                        LabeledContent("Environment", value: AppEnvironment.current.displayName)
                        LabeledContent("Version", value: AppEnvironment.versionDescription)
                        Link("Privacy policy", destination: PrivacyLinks.policy)
                        Link("Help and contact", destination: PrivacyLinks.support)
                    }
                }
                .editorialRow()
            }
            .editorialCanvas()
            .tint(Theme.terracotta)
            .tabTitle("Settings")
            .closetExportSheet(export)
        }
        .task {
            if model == nil {
                model = SettingsModel(secrets: dependencies.secrets, exportVisibility: dependencies.exportVisibility)
            }
            if export == nil {
                export = ClosetExportModel(container: modelContext.container)
            }
            await model?.loadExportVisibility()
        }
    }
}

#if DEBUG
#Preview {
    SettingsView()
        .environment(\.dependencies, .preview())
        .environment(PreviewData.captureModel)
        .environment(AIConsentModel(store: PreviewConsent()))
        .environment(PreviewData.temperatureUnit)
        .modelContainer(PreviewData.container)
}
#endif
