import SwiftUI

/// The AI command part of the settings window: one section per command with
/// the launcher shortcut, which shows the built-in one as its placeholder while
/// it is empty.
struct AICommandSettingsSection: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        ForEach(AICommand.builtInCommands, id: \.id) { command in
            Section {
                TextField(
                    "Shortcut",
                    text: makeKeywordBinding(for: command),
                    prompt: Text(command.keyword)
                )
            } header: {
                Text("AI Command: \(command.title)")
            } footer: {
                makeFooter(for: command)
            }
        }
    }

    private func makeFooter(for command: AICommand) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(
                "Type the shortcut, a space, and the text in the launcher to run the command "
                    + "on that text. An empty field keeps \"\(command.keyword)\"."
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

    private func makeKeywordBinding(for command: AICommand) -> Binding<String> {
        Binding(
            get: { settings.aiCommandKeywords[command.id] ?? "" },
            set: { settings.updateAICommandKeyword($0, for: command) }
        )
    }
}
