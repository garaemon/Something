import SwiftUI

/// The language model part of the settings window: the base URL of the local
/// server, and the model field with a menu of the models that the server lists.
/// The field keeps manual entry for a server that is not running.
struct LanguageModelSettingsSection: View {
    @ObservedObject var settings: AppSettings
    @StateObject private var modelListLoader: LLMModelListLoader

    init(settings: AppSettings, fetchModelNames: @escaping LLMModelFetcher) {
        self.settings = settings
        _modelListLoader = StateObject(
            wrappedValue: LLMModelListLoader(fetchModelNames: fetchModelNames)
        )
    }

    var body: some View {
        Section {
            TextField("Base URL", text: $settings.llmBaseURL)
                .onSubmit(refreshModels)
            LabeledContent("Model") {
                HStack {
                    TextField("Model", text: $settings.llmModelName, prompt: Text("gemma3"))
                        .labelsHidden()
                    modelMenu
                    Button(action: refreshModels) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .disabled(modelListLoader.state == .loading)
                    .help("Reload the models from the server")
                }
            }
        } header: {
            Text("Language Model")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("An OpenAI-compatible server on this Mac, such as Ollama or LM Studio.")
                if let statusMessage {
                    Text(statusMessage).foregroundStyle(statusColor)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .onAppear(perform: refreshModels)
    }

    private var modelMenu: some View {
        Menu {
            ForEach(modelListLoader.state.modelNames, id: \.self) { modelName in
                Button {
                    settings.llmModelName = modelName
                } label: {
                    if modelName == settings.llmModelName {
                        Label(modelName, systemImage: "checkmark")
                    } else {
                        Text(modelName)
                    }
                }
            }
        } label: {
            Image(systemName: "chevron.up.chevron.down")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(modelListLoader.state.modelNames.isEmpty)
        .help("Choose a model that the server lists")
    }

    private var statusMessage: String? {
        switch modelListLoader.state {
        case .idle:
            return nil
        case .loading:
            return "Loading the models from the server…"
        case .loaded(let modelNames):
            guard modelNames.isEmpty else { return nil }
            return "The server lists no models. Type the model name instead."
        case .failed(let reason):
            return "\(reason) Type the model name instead."
        }
    }

    private var statusColor: Color {
        if case .failed = modelListLoader.state { return .orange }
        return .secondary
    }

    private func refreshModels() {
        modelListLoader.refresh(baseURL: settings.llmBaseURL)
    }
}
