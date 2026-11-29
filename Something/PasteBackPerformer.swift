import Foundation

/// Why a paste back left the text on the pasteboard instead of pasting it.
enum PasteBackFailure: Equatable {
    /// No other application was in front before the launcher opened.
    case noTargetApplication
    /// Posting Cmd+V needs the Accessibility permission.
    case cannotPostPasteKey
    /// The target application did not come to the front in time, for example
    /// because it quit.
    case targetNotActivated
    /// The Cmd+V event could not be sent.
    case pasteKeyNotPosted
}

/// How a paste back ended.
enum PasteBackOutcome: Equatable {
    /// Cmd+V went to the target application, and the previous pasteboard
    /// contents came back afterward.
    case pasted
    /// The text stays on the pasteboard, so that the user can paste it by hand.
    case leftOnPasteboard(PasteBackFailure)
}

extension PasteboardSnapshot {
    /// A pasteboard that holds `text` as plain text only.
    static func plainText(_ text: String) -> PasteboardSnapshot {
        // The raw value of NSPasteboard.PasteboardType.string.
        PasteboardSnapshot(items: [["public.utf8-plain-text": Data(text.utf8)]])
    }
}

/// Pastes text into an application, replacing its selection: puts the text on
/// the pasteboard, brings the application to the front, sends Cmd+V, and
/// restores the previous pasteboard contents.
///
/// Paste back of AI results uses it, and snippets or a clipboard history can
/// later. Every system call is injected, so tests use fakes.
@MainActor
struct PasteBackPerformer {
    let pasteboard: SelectionPasteboard
    /// Whether `postPasteKey` can work, such as with the Accessibility
    /// permission.
    let canPostPasteKey: () -> Bool
    let activateApplication: @MainActor (SourceApplication) -> Void
    let isApplicationFrontmost: @MainActor (SourceApplication) -> Bool
    /// Posts Cmd+V and returns whether the event was sent.
    let postPasteKey: () -> Bool
    /// Runs the closure after the given number of seconds on the main thread.
    let schedule: (TimeInterval, @escaping @MainActor () -> Void) -> Void
    let activationPollInterval: TimeInterval
    let maximumActivationPollCount: Int
    /// The pause between the target coming to the front and Cmd+V, so that
    /// its key window takes the keyboard focus first.
    let pasteKeyDelay: TimeInterval
    /// The pause between Cmd+V and the restore, so that the target reads the
    /// pasted text before the previous contents come back.
    let restoreDelay: TimeInterval

    /// Pastes `text` into `target`. The launcher must be hidden already, so
    /// that `target` can take the keyboard focus.
    ///
    /// Without a target, without the permission, or when the target does not
    /// come to the front, the text stays on the pasteboard. `completion` runs
    /// once with the outcome, after the restore when the paste worked.
    func paste(
        _ text: String,
        into target: SourceApplication?,
        completion: @escaping @MainActor (PasteBackOutcome) -> Void = { _ in }
    ) {
        let originalSnapshot = pasteboard.readSnapshot()
        pasteboard.restore(.plainText(text))
        guard let target else {
            completion(.leftOnPasteboard(.noTargetApplication))
            return
        }
        // Activated even without the permission, so that the user can press
        // Cmd+V there by hand.
        activateApplication(target)
        guard canPostPasteKey() else {
            completion(.leftOnPasteboard(.cannotPostPasteKey))
            return
        }
        let pastedChangeCount = pasteboard.changeCount
        waitUntilFrontmost(
            target,
            remainingPollCount: maximumActivationPollCount,
            then: { isFrontmost in
                guard isFrontmost else {
                    completion(.leftOnPasteboard(.targetNotActivated))
                    return
                }
                postPasteKeyThenRestore(
                    originalSnapshot,
                    pastedChangeCount: pastedChangeCount,
                    completion: completion
                )
            }
        )
    }

    private func waitUntilFrontmost(
        _ target: SourceApplication,
        remainingPollCount: Int,
        then onDecided: @escaping @MainActor (Bool) -> Void
    ) {
        if isApplicationFrontmost(target) {
            onDecided(true)
            return
        }
        guard remainingPollCount > 0 else {
            onDecided(false)
            return
        }
        after(
            activationPollInterval,
            run: {
                waitUntilFrontmost(
                    target,
                    remainingPollCount: remainingPollCount - 1,
                    then: onDecided
                )
            }
        )
    }

    private func postPasteKeyThenRestore(
        _ originalSnapshot: PasteboardSnapshot,
        pastedChangeCount: Int,
        completion: @escaping @MainActor (PasteBackOutcome) -> Void
    ) {
        after(
            pasteKeyDelay,
            run: {
                guard postPasteKey() else {
                    completion(.leftOnPasteboard(.pasteKeyNotPosted))
                    return
                }
                after(
                    restoreDelay,
                    run: {
                        // A copy during the pause, by the user or the target,
                        // wins over the old contents.
                        if pasteboard.changeCount == pastedChangeCount {
                            pasteboard.restore(originalSnapshot)
                        }
                        completion(.pasted)
                    }
                )
            }
        )
    }

    private func after(_ delay: TimeInterval, run work: @escaping @MainActor () -> Void) {
        schedule(delay, work)
    }
}
