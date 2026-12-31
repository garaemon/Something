import AppKit

/// Shows one question of the mascot at a time, at a corner of the screen, until
/// the user answers or closes it, or until it was ignored for a while.
@MainActor
final class CheckInPresenter {
    /// The time after which an unanswered question leaves.
    private let displayDuration: TimeInterval
    /// The longest wait for the first frame of the mascot. The question matters
    /// more than the mascot, which never renders without Metal.
    private let revealTimeout: TimeInterval
    private(set) var panel: CheckInPanel?

    init(displayDuration: TimeInterval = 60, revealTimeout: TimeInterval = 1) {
        self.displayDuration = displayDuration
        self.revealTimeout = revealTimeout
    }

    /// Replaces the current question, if one shows. Every button also closes the
    /// bubble.
    func show(
        _ question: CheckInQuestion,
        buttons: [CheckInButton],
        model: MascotModel,
        within screenVisibleFrame: CGRect
    ) {
        close()
        let closingButtons = buttons.map { button in
            CheckInButton(
                title: button.title,
                perform: { [weak self] in
                    self?.close()
                    button.perform()
                }
            )
        }
        let content = CheckInView(
            question: question,
            buttons: closingButtons,
            model: model,
            close: { [weak self] in self?.close() },
            onFirstFrameRendered: { [weak self] in self?.panel?.alphaValue = 1 }
        )
        let newPanel = CheckInPanel.make(
            content: content,
            frame: CheckInPanelLayout.frame(within: screenVisibleFrame)
        )
        panel = newPanel
        newPanel.orderFrontRegardless()
        run(after: revealTimeout, whileShowing: newPanel) { $0.panel?.alphaValue = 1 }
        run(after: displayDuration, whileShowing: newPanel) { $0.close() }
    }

    func close() {
        guard let closedPanel = panel else { return }
        panel = nil
        // Dropping the content stops the SceneKit view from rendering. It waits
        // for the next turn of the run loop, because a button of the content may
        // still handle its click.
        closedPanel.orderOut(nil)
        DispatchQueue.main.async { closedPanel.contentView = nil }
    }

    private func run(
        after delay: TimeInterval,
        whileShowing shownPanel: CheckInPanel,
        _ action: @escaping @MainActor (CheckInPresenter) -> Void
    ) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak shownPanel] in
            MainActor.assumeIsolated {
                guard let self, let shownPanel, self.panel === shownPanel else { return }
                action(self)
            }
        }
    }
}
