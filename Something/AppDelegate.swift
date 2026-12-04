import Cocoa
import Combine
import HotKey
import SwiftUI

// Remove NSWindowDelegate conformance from AppDelegate
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {
    var registeredHotKeys: [HotKey] = []
    // Tests replace the installer, because a real tap would swallow the
    // developer's keystrokes.
    var keyEventTapInstaller: KeyEventTapInstalling = CGKeyEventTapInstaller()
    var isAccessibilityTrusted: () -> Bool = CGKeyEventTapInstaller.isAccessibilityTrusted
    // The bindings that need a left or right modifier go through this monitor
    // instead of Carbon. The lazy monitor takes the installer on first use, so
    // tests must replace the installer before they touch the monitor.
    private(set) lazy var sidedHotKeyMonitor = SidedHotKeyMonitor(
        installer: keyEventTapInstaller,
        isAccessibilityTrusted: isAccessibilityTrusted,
        runCommand: { [weak self] in self?.run($0) }
    )
    // Tests replace the settings to keep off the user's real UserDefaults.
    var settings = AppSettings()
    private lazy var settingsWindowPresenter = SettingsWindowPresenter(
        makeContent: { [unowned self] in
            SettingsView(
                settings: self.settings,
                sidedHotKeyMonitor: self.sidedHotKeyMonitor,
                fetchLLMModelNames: self.fetchLLMModelNames
            )
        })
    var settingsWindow: NSWindow? { settingsWindowPresenter.window }
    private var settingsSubscriptions: Set<AnyCancellable> = []
    // Tests replace the stores to keep off the user's real scratch and quicklinks files.
    var scratchStore = ScratchStore.makeDefault()
    var quicklinkStore = QuicklinkStore.makeDefault()
    private(set) var scratchWindowController: ScratchWindowController?
    var window: NSWindow?  // Keep a reference to the window
    // Add a strong reference to the new window controller
    var windowController: SomethingWindowController?
    // The mascot stands on or beside the launcher in a window of its own.
    private(set) var mascotPanel: MascotPanel?
    // Tests replace the catalog to avoid scanning the real application folders.
    var applicationCatalog = ApplicationCatalog.makeDefault()
    var windowCatalog = WindowCatalog.makeDefault()
    var repositoryCatalog = RepositoryCatalog.makeDefault()
    var fileCatalog = FileCatalog.makeDefault()
    // The launcher waits up to this many seconds for the window list before it
    // shows, so that its first frame already lists the windows (issue #76).
    var windowListWaitTimeout: TimeInterval = 0.15
    // Set while the launcher waits for the window list. A second hot key press
    // shows the waiting launcher at once instead of opening another one.
    private var revealPendingLauncher: (() -> Void)?
    // Reads the selection of the frontmost application before the launcher
    // takes focus. The default captures nothing, so that a test that opens the
    // launcher never posts a synthetic Cmd+C to the developer's desktop;
    // applicationDidFinishLaunching installs the real capturer.
    var captureSelection: () -> CapturedSelection = { .empty }
    // Lists the models of the language model server for the settings window. The
    // default lists none, so that a test that opens the settings never reaches a
    // server; applicationDidFinishLaunching installs the real request.
    var fetchLLMModelNames: LLMModelFetcher = { _ in [] }
    // The pick of the Random placement setting. Tests replace it to get a fixed one.
    var pickRandomMascotPlacement: ([MascotPlacement]) -> MascotPlacement = {
        $0.randomElement() ?? .top
    }
    // Tests replace the call to keep the test host's own activation policy.
    var applyActivationPolicy: (NSApplication.ActivationPolicy) -> Void =
        AppDelegate.switchActivationPolicy
    // The launcher shows the previous scan immediately, because scanning the
    // folders on the main thread delays the window after the hotkey.
    private var cachedApplications: [LaunchableApplication] = []
    // Walking the repositories folder or a file folder, such as ~/Documents,
    // touches many directories, which would delay the window on the main
    // thread. Each list loads on its own queue so that a slow walk does not
    // delay the other lists.
    private lazy var repositoryLoader = makeRepositoryLoader()
    private lazy var fileLoader = makeFileLoader()
    private(set) var launcherViewModel: LauncherViewModel?
    // A serial queue delivers scans in the order they started, so a slow
    // older scan never overwrites a newer result.
    private let applicationScanQueue = DispatchQueue(
        label: "com.garaemon.Something.applicationScan",
        qos: .userInitiated
    )
    // Windows get their own queue so that a slow folder scan does not delay
    // the window list, which the user expects right after the hotkey.
    let windowListQueue = DispatchQueue(
        label: "com.garaemon.Something.windowList",
        qos: .userInitiated
    )

    func applicationDidFinishLaunching(_ aNotification: Notification) {
        let selectionCapturer = SelectionCapturer.makeDefault()
        captureSelection = { selectionCapturer.captureSelection(fallback: .none) }
        fetchLLMModelNames = { try await LLMModelLister(baseURL: $0).fetchModelNames() }
        refreshApplicationsInBackground()
        repositoryLoader.refresh()
        fileLoader.refresh()
        startObservingSettings()
    }

    /// Registers the hot key bindings from the settings, registers them again
    /// whenever the settings change them, and pauses them while recording a new
    /// one. Also rescans the repositories or the files whenever the settings
    /// change their folders, and shows or hides the Dock icon as the settings say.
    func startObservingSettings() {
        settingsSubscriptions.removeAll()
        // @Published emits before the property changes, so the sinks use the
        // emitted value instead of reading the settings back.
        settings.$hotKeyBindings
            .removeDuplicates()
            .sink { [weak self] bindings in self?.registerHotKeys(bindings) }
            .store(in: &settingsSubscriptions)
        settings.$recordingBindingID
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] isRecording in
                for hotKey in self?.registeredHotKeys ?? [] { hotKey.isPaused = isRecording }
                self?.sidedHotKeyMonitor.isPaused = isRecording
            }
            .store(in: &settingsSubscriptions)
        settings.$shouldShowDockIcon
            .removeDuplicates()
            .sink { [weak self] shouldShowDockIcon in
                self?.applyActivationPolicy(shouldShowDockIcon ? .regular : .accessory)
            }
            .store(in: &settingsSubscriptions)
        settings.$repositoryRootPath
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] rootPath in self?.repositoryLoader.refresh(pendingKey: rootPath) }
            .store(in: &settingsSubscriptions)
        settings.$fileFolderPaths
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] folderPaths in self?.fileLoader.refresh(pendingKey: folderPaths) }
            .store(in: &settingsSubscriptions)
    }

    /// Shows the settings window, creating it on first use.
    func openSettings() {
        settingsWindowPresenter.show()
    }

    func openWindow() {
        revealPendingLauncher?()
        if let existingWindow = window, existingWindow.isVisible {
            NSApplication.shared.activate()
            existingWindow.makeKeyAndOrderFront(nil)
            return
        }

        // Read before the window takes the key focus, which hides the
        // frontmost application and its selection.
        let selectionBeforeOpening = captureSelection()
        let targetScreen = launcherTargetScreen()
        let newWindow = NSWindow(
            contentRect: NSRect(origin: .zero, size: LauncherView.minimumSize),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        newWindow.center()
        newWindow.setFrameAutosaveName("SomethingWindow")
        // The autosave restores the last size, which the chosen screen keeps.
        if let targetScreen { place(launcher: newWindow, on: targetScreen) }
        // ARC owns the window through `window`. Letting AppKit also release it on
        // close over-releases it and crashes when the autorelease pool drains.
        newWindow.isReleasedWhenClosed = false

        // Add this line to disable window restoration for this window
        newWindow.restorationClass = nil

        // Create an instance of the new window controller
        let newWindowController = SomethingWindowController()
        // Set the delegate of the new window to the new controller instance
        newWindow.delegate = newWindowController

        // Set the closure for when the window should be released
        newWindowController.onWindowRelease = { [weak self] in
            self?.closeMascotPanel()
            // When the window is released (hidden/closed), nil out the references
            self?.window?.orderOut(nil)  // Ensure it's hidden if not already
            self?.window = nil
            self?.windowController = nil  // Release the strong reference to the controller
            self?.launcherViewModel?.closeResult()
            self?.launcherViewModel = nil
            self?.revealPendingLauncher = nil
        }

        newWindow.contentView = NSHostingView(
            rootView: makeLauncherView(in: newWindow, selection: selectionBeforeOpening)
        )
        // Rescan on every open so that newly installed applications reach the
        // open launcher when the scan finishes.
        refreshApplicationsInBackground()
        repositoryLoader.refresh()
        fileLoader.refresh()

        self.window = newWindow  // Store reference to the new window
        self.windowController = newWindowController  // Store strong reference to the controller

        // Keeps the launcher key but transparent until the window list arrives,
        // so that its first visible frame lists the windows, and the keys typed
        // meanwhile reach it instead of the app in front.
        newWindow.alphaValue = 0
        // Activate before ordering the window front so that the window becomes
        // key and the query field can take keyboard focus.
        NSApplication.shared.activate()
        newWindow.makeKeyAndOrderFront(nil)
        let reveal = makeLauncherReveal(newWindow, controller: newWindowController)
        revealPendingLauncher = reveal
        refreshWindowsInBackground(onLoaded: reveal)
        DispatchQueue.main.asyncAfter(deadline: .now() + windowListWaitTimeout) {
            MainActor.assumeIsolated { reveal() }
        }
    }

    // The returned closure makes the launcher opaque at most once, and never
    // after the launcher was closed or replaced by another one.
    private func makeLauncherReveal(
        _ launcher: NSWindow,
        controller: SomethingWindowController
    ) -> () -> Void {
        { [weak self, weak launcher] in
            guard let self, let launcher, self.window === launcher,
                self.revealPendingLauncher != nil
            else { return }
            self.revealPendingLauncher = nil
            launcher.alphaValue = 1
            self.attachMascotPanel(to: launcher, controller: controller)
        }
    }

    // Attached after the launcher is ordered front so that the panel never competes
    // for key status; it also cannot become key by itself.
    private func attachMascotPanel(to launcher: NSWindow, controller: SomethingWindowController) {
        guard let viewModel = launcherViewModel else { return }
        // Only placements that fit on the screen are offered, so that the robot is not clipped.
        let fitting =
            launcher.screen.map {
                MascotPanelLayout.placements(
                    fittingLauncherFrame: launcher.frame,
                    within: $0.visibleFrame
                )
            } ?? MascotPlacement.allCases
        let placement = settings.mascotPlacementPreference.placement(
            among: fitting,
            pickRandom: pickRandomMascotPlacement
        )
        let panel = MascotPanel.make(
            viewModel: viewModel,
            launcherFrame: launcher.frame,
            placement: placement,
            model: settings.mascotModel
        )
        launcher.addChildWindow(panel, ordered: .above)
        mascotPanel = panel
        controller.onWindowResize = { [weak self, weak launcher] in
            guard let launcher else { return }
            self?.mascotPanel?.reposition(forLauncherFrame: launcher.frame)
        }
    }

    // Safe to call twice, because both close and resign-key release the window.
    private func closeMascotPanel() {
        guard let panel = mascotPanel else { return }
        mascotPanel = nil
        window?.removeChildWindow(panel)
        // Dropping the content stops the SceneKit view from rendering.
        panel.contentView = nil
        panel.orderOut(nil)
        panel.close()
    }

    private func makeLauncherView(
        in window: NSWindow,
        selection: CapturedSelection
    ) -> LauncherView {
        let viewModel = LauncherViewModel(sources: [
            // The result comes first, as in Raycast: an expression rarely
            // matches a window or an application, and Return copies it.
            CalculatorSource(copyText: PasteboardWriter.copyText),
            UnitConversionSource(copyText: PasteboardWriter.copyText),
            // A quicklink the user named comes before partial matches, so that `gh` opens it.
            QuicklinkSource.makeDefault(store: quicklinkStore),
            makeDictionarySource(selectedText: selection.text),
            Self.makeWindowSource([]),
            Self.makeApplicationSource(cachedApplications),
            Self.makeRepositorySource(repositoryLoader.cachedItems),
            // The title match takes partial words, such as `e`, which would
            // push windows and applications down if the rows came first.
            makeAICommandSource(selectedText: selection.text),
            // The commands match only their own names, so they would sit
            // below up to 50 file rows if they came after the files.
            SettingsSource(openSettings: { [weak self] in self?.openSettings() }),
            ScratchSource(openScratch: { [weak self] in self?.openScratch() }),
            CaptureSource(startCapture: { [weak self] in self?.startCapture($0) }),
            Self.makeFileSource(fileLoader.cachedItems),
            WebSearchSource(
                engines: WebSearchEngine.launcherEngines,
                openURL: { NSWorkspace.shared.open($0) }
            ),
            AddTaskSource(captureTask: { [weak self] in self?.captureTask(titled: $0) }),
        ])
        viewModel.capturedSelection = selection
        launcherViewModel = viewModel
        viewModel.pasteText = { [weak self] in self?.pasteBack($0, into: $1) }
        return Self.makeLauncherView(viewModel: viewModel, window: window)
    }

    private func refreshApplicationsInBackground() {
        let catalog = applicationCatalog
        applicationScanQueue.async { [weak self] in
            // Sorted here, off the main thread, so that the source's own sort
            // on the main thread only confirms the order.
            let applications = ApplicationMatcher.sortByName(
                catalog.loadApplications(),
                name: \.name
            )
            DispatchQueue.main.async {
                self?.cachedApplications = applications
                self?.launcherViewModel?.replaceSource(Self.makeApplicationSource(applications))
            }
        }
    }

    // Windows are not cached, because they open, close, and change titles
    // far more often than applications are installed. A load that outlives
    // its launcher is dropped, because its windows may have closed since.
    private func refreshWindowsInBackground(onLoaded: @escaping @MainActor () -> Void) {
        let catalog = windowCatalog
        let targetViewModel = launcherViewModel
        windowListQueue.async { [weak self] in
            let windows = catalog.loadWindows()
            DispatchQueue.main.async {
                guard let self, let targetViewModel,
                    self.launcherViewModel === targetViewModel
                else { return }
                targetViewModel.replaceSource(Self.makeWindowSource(windows))
                onLoaded()
            }
        }
    }
}

// Sources and actions of launcher candidates. They keep no state of the delegate.
extension AppDelegate {
    private static func makeLauncherView(
        viewModel: LauncherViewModel,
        window: NSWindow
    ) -> LauncherView {
        LauncherView(
            viewModel: viewModel,
            dismiss: { [weak window] in window?.close() },
            copyText: PasteboardWriter.copyText
        )
    }

    private static func makeWindowSource(_ windows: [SwitchableWindow]) -> WindowSource {
        WindowSource(windows: windows, raiseWindow: WindowRaiser.raiseWindow)
    }

    private static func makeApplicationSource(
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

extension AppDelegate {
    /// Shows the Python scratch window, creating it on first use, or again when the last
    /// window could not read the scratch file.
    func openScratch() {
        let controller =
            scratchWindowController?.reuseIfShowingFile()
            ?? ScratchWindowController(store: scratchStore)
        scratchWindowController = controller
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        scratchWindowController?.saveNow()
    }
}
