import SwiftUI

/// The settings section of the two languages that Translate translates
/// between. Picking the language of the other picker swaps the two.
struct TranslationSettingsSection: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Section {
            Picker("Your language", selection: nativeLanguageBinding) {
                languageItems
            }
            Picker("Other language", selection: foreignLanguageBinding) {
                languageItems
            }
        } header: {
            Text("Translation")
        } footer: {
            Text(
                "Translate turns text in your language into the other language, "
                    + "and any other text into your language."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private var languageItems: some View {
        ForEach(TranslationLanguage.allCases, id: \.self) { language in
            Text(language.name).tag(language)
        }
    }

    private var nativeLanguageBinding: Binding<TranslationLanguage> {
        Binding(
            get: { settings.translationLanguagePair.nativeLanguage },
            set: {
                settings.translationLanguagePair =
                    settings.translationLanguagePair.replacingNativeLanguage(with: $0)
            }
        )
    }

    private var foreignLanguageBinding: Binding<TranslationLanguage> {
        Binding(
            get: { settings.translationLanguagePair.foreignLanguage },
            set: {
                settings.translationLanguagePair =
                    settings.translationLanguagePair.replacingForeignLanguage(with: $0)
            }
        )
    }
}
