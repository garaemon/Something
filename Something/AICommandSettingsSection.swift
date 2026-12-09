import SwiftUI

/// The AI command part of the settings window: one section per command with
/// the launcher shortcut, which shows the built-in one as its placeholder while
/// it is empty, and an editor of the prompt under a disclosure triangle.
struct AICommandSettingsSection: View {
    @ObservedObject var settings: AppSettings

    private static let promptEditorHeight: CGFloat = 200

    var body: some View {
        ForEach(AICommand.builtInCommands, id: \.id) { command in
            Section {
                TextField(
                    "Shortcut",
                    text: makeKeywordBinding(for: command),
                    prompt: Text(command.keyword)
                )
                DisclosureGroup("Prompt") {
                    makePromptEditor(for: command)
                }
            } header: {
                Text("AI Command: \(command.title)")
            } footer: {
                makeFooter(for: command)
            }
        }
    }

    private func makePromptEditor(for command: AICommand) -> some View {
        VStack(alignment: .trailing) {
            TextEditor(text: makePromptBinding(for: command))
                .font(.system(.caption, design: .monospaced))
                .frame(height: Self.promptEditorHeight)
            Button("Restore Built-in Prompt") {
                settings.aiCommandPrompts[command.id] = nil
            }
            .disabled(settings.aiCommandPrompts[command.id] == nil)
        }
    }

    private func makeFooter(for command: AICommand) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "Type the shortcut, a space, and the text in the launcher to run the command "
                    + "on that text. An empty field keeps \"\(command.keyword)\". In the prompt, "
                    + "\(AIPromptTemplate.textPlaceholder) stands for the text, and "
                    + "\(AIPromptTemplate.targetLanguagePlaceholder) for the language of the "
                    + "Translation section that the text goes into."
            )
            if sharesKeyword(command.id) {
                Text("Another AI command has the same shortcut. The launcher lists both.")
                    .foregroundStyle(.orange)
            }
            if overridesDictionaryLookup(command.id) {
                Text(
                    "The dictionary also starts with \"\(DictionarySource.prefix)\". "
                        + "Return runs this command instead of the lookup."
                )
                .foregroundStyle(.orange)
            }
            if hasInvalidKeyword(for: command.id) {
                Text("A shortcut must be one word. \"\(command.keyword)\" works until then.")
                    .foregroundStyle(.orange)
            }
            if hasInvalidPrompt(for: command.id) {
                Text(
                    "The prompt needs \(AIPromptTemplate.textPlaceholder). "
                        + "The built-in prompt works until then."
                )
                .foregroundStyle(.orange)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func sharesKeyword(_ commandID: AICommandID) -> Bool {
        AICommand.findCommandsWithSharedKeywords(in: settings.aiCommands).contains(commandID)
    }

    private func overridesDictionaryLookup(_ commandID: AICommandID) -> Bool {
        settings.aiCommands.contains { command in
            command.id == commandID && AICommandSource.overridesDictionaryLookup(command)
        }
    }

    private func hasInvalidKeyword(for commandID: AICommandID) -> Bool {
        guard let keyword = settings.aiCommandKeywords[commandID] else { return false }
        return AICommand.parseKeyword(keyword) == nil
    }

    private func hasInvalidPrompt(for commandID: AICommandID) -> Bool {
        guard let prompt = settings.aiCommandPrompts[commandID] else { return false }
        return AIPromptTemplate.parse(prompt) == nil
    }

    private func makeKeywordBinding(for command: AICommand) -> Binding<String> {
        Binding(
            get: { settings.aiCommandKeywords[command.id] ?? "" },
            set: { settings.updateAICommandKeyword($0, for: command) }
        )
    }

    // The editor starts with the built-in prompt. Text equal to it removes the
    // entry, so that the command follows the built-in prompt if a later
    // version improves it.
    private func makePromptBinding(for command: AICommand) -> Binding<String> {
        let builtInTemplate = command.promptTemplate.template
        return Binding(
            get: { settings.aiCommandPrompts[command.id] ?? builtInTemplate },
            set: { editedPrompt in
                settings.aiCommandPrompts[command.id] =
                    editedPrompt == builtInTemplate ? nil : editedPrompt
            }
        )
    }
}
