import Combine
import Foundation
import HotKey

/// User preferences, saved to `UserDefaults` on every change.
@MainActor
final class AppSettings: ObservableObject {
    // Spotlight holds Command-Space by default, so the user must turn that shortcut off first.
    static let defaultHotKeyCombo = KeyCombo(key: .space, modifiers: [.command])
    /// `~/ghq`, the default root of ghq.
    static let defaultRepositoryRootPath = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("ghq").path
    /// `~/org`, the default folder of the Org files.
    static let defaultOrgDirectoryPath = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("org").path
    /// `~/Downloads` and `~/Documents`.
    static let defaultFileFolderPaths = ["Downloads", "Documents"].map {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent($0).path
    }

    /// Ollama's OpenAI-compatible endpoint.
    static let defaultLLMBaseURL = "http://localhost:11434/v1"
    // Empty until the user picks a model, because each runtime lists its own.
    // LocalLLMProvider reports an empty model before it sends a request.
    static let defaultLLMModelName = ""

    private enum StorageKey {
        // Before bindings existed, the settings held this single launcher hot key.
        static let legacyHotKey = "hotKey"
        static let hotKeyBindings = "hotKeyBindings"
        static let mascotHeadColor = "mascotHeadColor"
        static let mascotBodyColor = "mascotBodyColor"
        static let repositoryRootPath = "repositoryRootPath"
        static let fileFolderPaths = "fileFolderPaths"
        static let orgDirectoryPath = "orgDirectoryPath"
        static let shouldShowDockIcon = "shouldShowDockIcon"
        static let launcherScreenPlacement = "launcherScreenPlacement"
        static let mascotPlacementPreference = "mascotPlacementPreference"
        static let llmBaseURL = "llmBaseURL"
        static let llmModelName = "llmModelName"
        static let aiCommandKeywords = "aiCommandKeywords"
        static let aiCommandPrompts = "aiCommandPrompts"
        static let translationNativeLanguage = "translationNativeLanguage"
        static let translationForeignLanguage = "translationForeignLanguage"
    }

    /// Global hot keys and the commands they run.
    @Published var hotKeyBindings: [HotKeyBinding] {
        didSet { saveHotKeyBindings() }
    }
    /// "#RRGGBB".
    @Published var mascotHeadColor: String {
        didSet { userDefaults.set(mascotHeadColor, forKey: StorageKey.mascotHeadColor) }
    }
    /// "#RRGGBB".
    @Published var mascotBodyColor: String {
        didSet { userDefaults.set(mascotBodyColor, forKey: StorageKey.mascotBodyColor) }
    }
    /// Absolute path of the folder that the launcher scans for git
    /// repositories.
    @Published var repositoryRootPath: String {
        didSet { userDefaults.set(repositoryRootPath, forKey: StorageKey.repositoryRootPath) }
    }
    /// Absolute paths of the folders whose files the launcher lists.
    @Published var fileFolderPaths: [String] {
        didSet { userDefaults.set(fileFolderPaths, forKey: StorageKey.fileFolderPaths) }
    }
    /// Absolute path of the folder that holds the Org files. The launcher
    /// captures tasks into `org-roam/daily/` under it.
    @Published var orgDirectoryPath: String {
        didSet { userDefaults.set(orgDirectoryPath, forKey: StorageKey.orgDirectoryPath) }
    }
    /// False keeps the app out of the Dock and the Command-Tab switcher, so
    /// that only the hot key reaches the launcher.
    @Published var shouldShowDockIcon: Bool {
        didSet { userDefaults.set(shouldShowDockIcon, forKey: StorageKey.shouldShowDockIcon) }
    }
    /// The screen that the launcher opens on.
    @Published var launcherScreenPlacement: LauncherScreenPlacement {
        didSet {
            userDefaults.set(
                launcherScreenPlacement.rawValue,
                forKey: StorageKey.launcherScreenPlacement
            )
        }
    }
    /// Where the mascot stands relative to the launcher, or random on each open.
    @Published var mascotPlacementPreference: MascotPlacementPreference {
        didSet {
            userDefaults.set(
                mascotPlacementPreference.rawValue,
                forKey: StorageKey.mascotPlacementPreference
            )
        }
    }
    /// Base URL of the local OpenAI-compatible server that AI commands call.
    @Published var llmBaseURL: String {
        didSet { userDefaults.set(llmBaseURL, forKey: StorageKey.llmBaseURL) }
    }
    /// Model that the local server runs, such as "gemma3".
    @Published var llmModelName: String {
        didSet { userDefaults.set(llmModelName, forKey: StorageKey.llmModelName) }
    }
    /// The keywords that the user gave the AI commands, as typed. A command
    /// without an entry, or with a keyword that is not one word, keeps its
    /// built-in keyword.
    @Published var aiCommandKeywords: [AICommandID: String] {
        didSet { saveAICommandTexts(aiCommandKeywords, forKey: StorageKey.aiCommandKeywords) }
    }
    /// The prompts that the user wrote for the AI commands. A command without
    /// an entry, or with a prompt without `{text}`, keeps its built-in prompt.
    @Published var aiCommandPrompts: [AICommandID: String] {
        didSet { saveAICommandTexts(aiCommandPrompts, forKey: StorageKey.aiCommandPrompts) }
    }
    /// The languages that Translate translates between.
    @Published var translationLanguagePair: TranslationLanguagePair {
        didSet { saveTranslationLanguagePair() }
    }
    /// True while the settings window waits for a new hot key. Every binding
    /// must be paused meanwhile, or Carbon takes the press before the window sees it.
    @Published var recordingBindingID: UUID?

    var isRecordingHotKey: Bool { recordingBindingID != nil }

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
        hotKeyBindings = Self.loadHotKeyBindings(from: userDefaults)
        mascotHeadColor =
            userDefaults.string(forKey: StorageKey.mascotHeadColor) ?? MascotModel.defaultHeadColor
        mascotBodyColor =
            userDefaults.string(forKey: StorageKey.mascotBodyColor) ?? MascotModel.defaultBodyColor
        repositoryRootPath =
            userDefaults.string(forKey: StorageKey.repositoryRootPath)
            ?? Self.defaultRepositoryRootPath
        fileFolderPaths =
            userDefaults.stringArray(forKey: StorageKey.fileFolderPaths)
            ?? Self.defaultFileFolderPaths
        orgDirectoryPath =
            userDefaults.string(forKey: StorageKey.orgDirectoryPath)
            ?? Self.defaultOrgDirectoryPath
        shouldShowDockIcon =
            userDefaults.object(forKey: StorageKey.shouldShowDockIcon) as? Bool ?? true
        launcherScreenPlacement =
            userDefaults.string(forKey: StorageKey.launcherScreenPlacement)
            .flatMap(LauncherScreenPlacement.init(rawValue:))
            ?? LauncherScreenPlacement.defaultPlacement
        mascotPlacementPreference =
            userDefaults.string(forKey: StorageKey.mascotPlacementPreference)
            .flatMap(MascotPlacementPreference.init(rawValue:))
            ?? MascotPlacementPreference.defaultPreference
        llmBaseURL = userDefaults.string(forKey: StorageKey.llmBaseURL) ?? Self.defaultLLMBaseURL
        llmModelName =
            userDefaults.string(forKey: StorageKey.llmModelName) ?? Self.defaultLLMModelName
        aiCommandKeywords = Self.loadAICommandTexts(
            from: userDefaults,
            forKey: StorageKey.aiCommandKeywords
        )
        aiCommandPrompts = Self.loadAICommandTexts(
            from: userDefaults,
            forKey: StorageKey.aiCommandPrompts
        )
        translationLanguagePair = Self.loadTranslationLanguagePair(from: userDefaults)
    }

    private static func loadHotKeyBindings(from userDefaults: UserDefaults) -> [HotKeyBinding] {
        let savedBindings = userDefaults.data(forKey: StorageKey.hotKeyBindings).flatMap {
            try? JSONDecoder().decode([LossyBinding].self, from: $0)
        }
        if let savedBindings { return savedBindings.compactMap(\.binding) }
        let legacyCombo = userDefaults.dictionary(forKey: StorageKey.legacyHotKey).flatMap(
            KeyCombo.init(dictionary:)
        )
        return [HotKeyBinding(keyCombo: legacyCombo ?? defaultHotKeyCombo, command: .openLauncher)]
    }

    private func saveHotKeyBindings() {
        guard let data = try? JSONEncoder().encode(hotKeyBindings) else { return }
        userDefaults.set(data, forKey: StorageKey.hotKeyBindings)
    }

    // Unknown command names, such as one a later version removed, are dropped.
    private static func loadAICommandTexts(
        from userDefaults: UserDefaults,
        forKey key: String
    ) -> [AICommandID: String] {
        let savedTexts = userDefaults.dictionary(forKey: key) as? [String: String] ?? [:]
        return Dictionary(
            uniqueKeysWithValues: savedTexts.compactMap { name, text in
                AICommandID(rawValue: name).map { ($0, text) }
            }
        )
    }

    private func saveAICommandTexts(_ texts: [AICommandID: String], forKey key: String) {
        let textsByName = Dictionary(
            uniqueKeysWithValues: texts.map { ($0.key.rawValue, $0.value) }
        )
        userDefaults.set(textsByName, forKey: key)
    }

    /// The built-in AI commands with the keywords and the prompts that the
    /// user gave them.
    var aiCommands: [AICommand] {
        AICommand.builtInCommands.map { builtInCommand in
            let keyword =
                aiCommandKeywords[builtInCommand.id].flatMap(AICommand.parseKeyword)
                ?? builtInCommand.keyword
            let promptTemplate =
                aiCommandPrompts[builtInCommand.id].flatMap(AIPromptTemplate.parse)
                ?? builtInCommand.promptTemplate
            return builtInCommand.replacingKeyword(with: keyword)
                .replacingPromptTemplate(with: promptTemplate)
        }
    }

    /// Appends a binding that opens the launcher on a combination that no
    /// binding holds. Does nothing when every suggestion is taken.
    func addHotKeyBinding() {
        guard let keyCombo = HotKeyBindingValidator.suggestFreeCombo(among: hotKeyBindings) else {
            return
        }
        hotKeyBindings.append(HotKeyBinding(keyCombo: keyCombo, command: .openLauncher))
    }

    func removeHotKeyBinding(id: UUID) {
        hotKeyBindings.removeAll { $0.id == id }
    }

    func updateCommand(_ command: HotKeyCommand, forBindingID id: UUID) {
        guard let index = hotKeyBindings.firstIndex(where: { $0.id == id }) else { return }
        hotKeyBindings[index].command = command
    }

    /// Sets the combination and the modifier sides of a binding. Returns false and changes
    /// nothing when another binding overlaps it, that is, when one key press could trigger both.
    @discardableResult
    func assignKeyCombo(
        _ keyCombo: KeyCombo,
        modifierSides: ModifierSides = ModifierSides(),
        toBindingID id: UUID
    ) -> Bool {
        guard
            HotKeyBindingValidator.isAvailable(
                keyCombo,
                modifierSides: modifierSides,
                forBindingID: id,
                among: hotKeyBindings
            ),
            let index = hotKeyBindings.firstIndex(where: { $0.id == id })
        else { return false }
        hotKeyBindings[index].keyCombo = keyCombo
        hotKeyBindings[index].modifierSides = modifierSides
        return true
    }

    /// The robot painted with the chosen skin colors.
    var mascotModel: MascotModel {
        MascotModel.default.recolored(headColor: mascotHeadColor, bodyColor: mascotBodyColor)
    }

    /// Saves `typedKeyword` as the shortcut of `command` as typed. An empty
    /// keyword drops the entry, so that the command follows its built-in
    /// keyword if a later version changes it.
    ///
    /// A keyword equal to the built-in one stays saved. The field calls this
    /// on every keystroke and shows the saved text, so dropping the entry
    /// would clear the field while the user types "proofreading".
    func updateAICommandKeyword(_ typedKeyword: String, for command: AICommand) {
        aiCommandKeywords[command.id] = typedKeyword.isEmpty ? nil : typedKeyword
    }

    /// Appends `path` to the file folders unless the list already holds it.
    func addFileFolder(_ path: String) {
        guard !fileFolderPaths.contains(path) else { return }
        fileFolderPaths.append(path)
    }

    func removeFileFolder(_ path: String) {
        fileFolderPaths.removeAll { $0 == path }
    }

    func resetToDefaults() {
        hotKeyBindings = [
            HotKeyBinding(keyCombo: Self.defaultHotKeyCombo, command: .openLauncher)
        ]
        mascotHeadColor = MascotModel.defaultHeadColor
        mascotBodyColor = MascotModel.defaultBodyColor
        repositoryRootPath = Self.defaultRepositoryRootPath
        fileFolderPaths = Self.defaultFileFolderPaths
        orgDirectoryPath = Self.defaultOrgDirectoryPath
        shouldShowDockIcon = true
        launcherScreenPlacement = LauncherScreenPlacement.defaultPlacement
        mascotPlacementPreference = MascotPlacementPreference.defaultPreference
        llmBaseURL = Self.defaultLLMBaseURL
        llmModelName = Self.defaultLLMModelName
        aiCommandKeywords = [:]
        aiCommandPrompts = [:]
        translationLanguagePair = .japaneseEnglish
    }
}

// The translation pair helpers live in an extension, which keeps the class
// body under SwiftLint's type_body_length limit.
extension AppSettings {
    // A pair that is missing, names an unknown language, or names one language
    // twice falls back to the default pair.
    private static func loadTranslationLanguagePair(
        from userDefaults: UserDefaults
    ) -> TranslationLanguagePair {
        let loadLanguage = { (key: String) in
            userDefaults.string(forKey: key).flatMap(TranslationLanguage.init(rawValue:))
        }
        guard let nativeLanguage = loadLanguage(StorageKey.translationNativeLanguage),
            let foreignLanguage = loadLanguage(StorageKey.translationForeignLanguage),
            let pair = TranslationLanguagePair(
                nativeLanguage: nativeLanguage,
                foreignLanguage: foreignLanguage
            )
        else { return .japaneseEnglish }
        return pair
    }

    private func saveTranslationLanguagePair() {
        userDefaults.set(
            translationLanguagePair.nativeLanguage.rawValue,
            forKey: StorageKey.translationNativeLanguage
        )
        userDefaults.set(
            translationLanguagePair.foreignLanguage.rawValue,
            forKey: StorageKey.translationForeignLanguage
        )
    }
}
