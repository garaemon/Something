import XCTest

@testable import Something

private final class FakePasteboard: SelectionPasteboard {
    var changeCount = 0
    var snapshot = PasteboardSnapshot(items: [["public.png": Data([1, 2, 3])]])
    private(set) var restoredSnapshots: [PasteboardSnapshot] = []

    func readSnapshot() -> PasteboardSnapshot { snapshot }

    func readString() -> String? { nil }

    func restore(_ snapshot: PasteboardSnapshot) {
        restoredSnapshots.append(snapshot)
        self.snapshot = snapshot
        changeCount += 1
    }

    func simulateCopy() {
        changeCount += 1
    }
}

/// Holds the scheduled work so that each test runs it step by step.
private final class FakeScheduler {
    private(set) var delays: [TimeInterval] = []
    private var pendingWork: [@MainActor () -> Void] = []

    func schedule(_ delay: TimeInterval, _ work: @escaping @MainActor () -> Void) {
        delays.append(delay)
        pendingWork.append(work)
    }

    var hasPendingWork: Bool { !pendingWork.isEmpty }

    @MainActor
    func runNext() {
        guard !pendingWork.isEmpty else { return }
        pendingWork.removeFirst()()
    }

    @MainActor
    func runAll() {
        while hasPendingWork { runNext() }
    }
}

@MainActor
final class PasteBackPerformerTests: XCTestCase {
    private let safari = SourceApplication(
        processIdentifier: 100, bundleIdentifier: "com.apple.Safari", name: "Safari")

    // XCTest creates a test case instance for each test, so every test
    // starts from fresh fakes.
    private let pasteboard = FakePasteboard()
    private let scheduler = FakeScheduler()
    private var activatedApplications: [SourceApplication] = []
    private var pasteKeyCount = 0
    private var outcomes: [PasteBackOutcome] = []

    private func makePerformer(
        canPostPasteKey: Bool = true,
        isFrontmost: @escaping () -> Bool = { true },
        postPasteKey: Bool = true
    ) -> PasteBackPerformer {
        PasteBackPerformer(
            pasteboard: pasteboard,
            canPostPasteKey: { canPostPasteKey },
            activateApplication: { [unowned self] in self.activatedApplications.append($0) },
            isApplicationFrontmost: { _ in isFrontmost() },
            postPasteKey: { [unowned self] in
                self.pasteKeyCount += 1
                return postPasteKey
            },
            schedule: { [unowned self] in self.scheduler.schedule($0, $1) },
            activationPollInterval: 0.02,
            maximumActivationPollCount: 3,
            pasteKeyDelay: 0.05,
            restoreDelay: 0.5
        )
    }

    private func paste(_ performer: PasteBackPerformer, into target: SourceApplication?) {
        performer.paste(
            "result",
            into: target,
            completion: { [unowned self] in self.outcomes.append($0) }
        )
    }

    func test_should_put_text_on_pasteboard_and_activate_target() {
        paste(makePerformer(), into: safari)

        XCTAssertEqual(pasteboard.restoredSnapshots.first, .plainText("result"))
        XCTAssertEqual(activatedApplications, [safari])
    }

    func test_should_post_paste_key_after_delay_once_target_is_frontmost() {
        paste(makePerformer(), into: safari)
        XCTAssertEqual(pasteKeyCount, 0)

        scheduler.runNext()

        XCTAssertEqual(pasteKeyCount, 1)
        XCTAssertEqual(scheduler.delays.first, 0.05)
    }

    func test_should_restore_previous_pasteboard_after_restore_delay() {
        let originalSnapshot = pasteboard.snapshot
        paste(makePerformer(), into: safari)
        scheduler.runNext()
        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])

        scheduler.runNext()

        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result"), originalSnapshot])
        XCTAssertEqual(scheduler.delays, [0.05, 0.5])
        XCTAssertEqual(outcomes, [.pasted])
    }

    func test_should_keep_newer_copy_instead_of_restoring() {
        paste(makePerformer(), into: safari)
        scheduler.runNext()
        pasteboard.simulateCopy()

        scheduler.runNext()

        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])
        XCTAssertEqual(outcomes, [.pasted])
    }

    func test_should_poll_until_target_becomes_frontmost() {
        var frontmostChecks = 0
        let performer = makePerformer(isFrontmost: {
            frontmostChecks += 1
            return frontmostChecks >= 3
        })

        paste(performer, into: safari)
        scheduler.runAll()

        XCTAssertEqual(pasteKeyCount, 1)
        XCTAssertEqual(scheduler.delays, [0.02, 0.02, 0.05, 0.5])
        XCTAssertEqual(outcomes, [.pasted])
    }

    func test_should_leave_text_on_pasteboard_when_target_never_becomes_frontmost() {
        paste(makePerformer(isFrontmost: { false }), into: safari)
        scheduler.runAll()

        XCTAssertEqual(pasteKeyCount, 0)
        XCTAssertEqual(scheduler.delays, [0.02, 0.02, 0.02])
        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])
        XCTAssertEqual(outcomes, [.leftOnPasteboard(.targetNotActivated)])
    }

    func test_should_leave_text_on_pasteboard_without_permission() {
        paste(makePerformer(canPostPasteKey: false), into: safari)

        XCTAssertFalse(scheduler.hasPendingWork)
        XCTAssertEqual(pasteKeyCount, 0)
        XCTAssertEqual(activatedApplications, [safari])
        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])
        XCTAssertEqual(outcomes, [.leftOnPasteboard(.cannotPostPasteKey)])
    }

    func test_should_leave_text_on_pasteboard_without_target() {
        paste(makePerformer(), into: nil)

        XCTAssertFalse(scheduler.hasPendingWork)
        XCTAssertTrue(activatedApplications.isEmpty)
        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])
        XCTAssertEqual(outcomes, [.leftOnPasteboard(.noTargetApplication)])
    }

    func test_should_leave_text_on_pasteboard_when_paste_key_is_not_posted() {
        paste(makePerformer(postPasteKey: false), into: safari)
        scheduler.runAll()

        XCTAssertEqual(pasteboard.restoredSnapshots, [.plainText("result")])
        XCTAssertEqual(outcomes, [.leftOnPasteboard(.pasteKeyNotPosted)])
    }

    func test_should_report_outcome_once() {
        paste(makePerformer(), into: safari)
        scheduler.runAll()

        XCTAssertEqual(outcomes.count, 1)
    }
}
