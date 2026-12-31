import Cocoa

// The launcher sources, built per slot. LauncherSourceSlot holds their order.
extension AppDelegate {
    // One flat case per slot keeps every source in view; SwiftLint counts each
    // case as a branch, although the switch holds no logic.
    /// The source of `slot` for a launcher that opened over `selection`. The
    /// window list starts empty and arrives later through `replaceSource`.
    func makeSource(  // swiftlint:disable:this cyclomatic_complexity
        for slot: LauncherSourceSlot,
        selection: CapturedSelection
    ) -> any CandidateSource {
        switch slot {
        case .calculator:
            return CalculatorSource(copyText: PasteboardWriter.copyText)
        case .unitConversion:
            return UnitConversionSource(copyText: PasteboardWriter.copyText)
        case .currencyConversion:
            return Self.makeCurrencyConversionSource(exchangeRateLoader?.rates)
        case .timeZoneConversion:
            return Self.makeTimeZoneConversionSource()
        case .quicklink:
            return QuicklinkSource.makeDefault(store: quicklinkStore)
        case .dictionary:
            return makeDictionarySource(selectedText: selection.text)
        case .emoji:
            return makeEmojiSource(selection: selection)
        case .window:
            return Self.makeWindowSource([])
        case .application:
            return Self.makeApplicationSource(cachedApplications)
        case .repository:
            return Self.makeRepositorySource(repositoryLoader.cachedItems)
        case .aiCommandShortcut:
            return makeAICommandSource(matching: .shortcut, selectedText: selection.text)
        case .aiCommandTitle:
            return makeAICommandSource(matching: .title, selectedText: selection.text)
        case .settings:
            return SettingsSource(openSettings: { [weak self] in self?.openSettings() })
        case .scratch:
            return ScratchSource(openScratch: { [weak self] in self?.openScratch() })
        case .capture:
            return CaptureSource(startCapture: { [weak self] in self?.startCapture($0) })
        case .checkIn:
            return CheckInSource(startCheckIn: { [weak self] in self?.startCheckIn() })
        case .task:
            return makeTaskSource(taskReminderMonitor?.lastScan ?? .empty)
        case .file:
            return Self.makeFileSource(fileLoader.cachedItems)
        case .webSearch:
            return WebSearchSource(
                engines: WebSearchEngine.launcherEngines,
                openURL: { NSWorkspace.shared.open($0) }
            )
        case .addTask:
            return AddTaskSource(captureTask: { [weak self] in self?.captureTask($0) })
        }
    }

    private func makeEmojiSource(selection: CapturedSelection) -> EmojiSource {
        EmojiSource(
            index: .bundled,
            pasteEmoji: { [weak self] in
                self?.pasteBack($0, into: selection.sourceApplication)
            },
            copyEmoji: PasteboardWriter.copyText
        )
    }

    static func makeTimeZoneConversionSource() -> TimeZoneConversionSource {
        TimeZoneConversionSource(
            now: Date.init,
            localTimeZone: .current,
            copyText: PasteboardWriter.copyText
        )
    }

    static func makeWindowSource(_ windows: [SwitchableWindow]) -> WindowSource {
        WindowSource(windows: windows, raiseWindow: WindowRaiser.raiseWindow)
    }

    static func makeApplicationSource(
        _ applications: [LaunchableApplication]
    ) -> ApplicationSource {
        ApplicationSource(applications: applications, launchApplication: launchApplication)
    }

    private static func launchApplication(_ application: LaunchableApplication) {
        NSWorkspace.shared.openApplication(
            at: application.url,
            configuration: NSWorkspace.OpenConfiguration()
        ) { _, error in
            guard let error else { return }
            NSLog("Failed to launch %@: %@", application.url.path, error.localizedDescription)
        }
    }
}
