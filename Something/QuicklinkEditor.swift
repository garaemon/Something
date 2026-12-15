import Combine
import Foundation

/// What the quicklinks section of the settings window shows.
enum QuicklinkEditorState: Equatable {
    case editable([Quicklink])
    /// The file exists but does not parse. The settings window shows the
    /// reason and writes nothing, so that the user's file survives.
    case readOnly(reason: String)
}

/// The quicklink that the editor sheet saves into.
enum QuicklinkEditTarget: Hashable, Identifiable {
    case new
    /// The quicklink at `index` when the sheet opened. A save fails unless the
    /// list still holds `original` there, because a hand edit can move it.
    case existing(index: Int, original: Quicklink)

    var id: Self { self }
}

/// Why a change of the quicklinks was not written.
enum QuicklinkEditError: Error, Equatable {
    case invalid(QuicklinkValidationError)
    case readOnly
    /// The file differs from the list that the user edited, such as after a
    /// hand edit. The editor shows the file instead.
    case fileChangedOnDisk
    /// The edited quicklink is no longer where the sheet found it, so a save
    /// from the same sheet can never succeed.
    case editedQuicklinkMoved
    case writeFailed(String)

    /// One sentence for the settings window.
    var message: String {
        switch self {
        case .invalid(let validationError):
            return validationError.message
        case .readOnly:
            return "quicklinks.json does not parse, so the settings window does not change it."
        case .fileChangedOnDisk:
            return "quicklinks.json changed on disk. The list now shows the file; try again."
        case .editedQuicklinkMoved:
            return "quicklinks.json changed on disk, and this quicklink moved or changed. "
                + "Cancel, then edit it again from the list."
        case .writeFailed(let reason):
            return "Cannot save quicklinks.json: \(reason)"
        }
    }
}

/// The outcome of one change of the quicklinks.
enum QuicklinkEditResult: Equatable {
    case saved
    case failed(QuicklinkEditError)

    /// The sentence that the settings window shows, or nil after a save.
    var errorMessage: String? {
        switch self {
        case .saved:
            return nil
        case .failed(let editError):
            return editError.message
        }
    }
}

/// Edits the quicklinks of a `QuicklinkStore`. The file stays the source of
/// truth: every change reads it again first, so that a hand edit made while
/// the settings window is open is never overwritten.
@MainActor
final class QuicklinkEditor: ObservableObject {
    let store: QuicklinkStore
    @Published private(set) var state: QuicklinkEditorState
    /// Why the last removal failed. The editor sheet shows the errors of a
    /// save itself, so a save only clears this.
    @Published private(set) var removeErrorMessage: String?

    init(store: QuicklinkStore) {
        self.store = store
        self.state = Self.makeState(from: store.load())
    }

    func reload() {
        state = Self.makeState(from: store.load())
        removeErrorMessage = nil
    }

    /// Validates `draft` and writes it as a new quicklink or in place of the
    /// one at the index of `target`.
    func save(_ draft: QuicklinkDraft, for target: QuicklinkEditTarget) -> QuicklinkEditResult {
        guard case .editable(let quicklinks) = state else { return .failed(.readOnly) }
        let otherNames = quicklinks.enumerated()
            .filter { !Self.isEdited(at: $0.offset, by: target) }
            .map(\.element.name)
        switch draft.validate(otherNames: otherNames) {
        case .failure(let validationError):
            return .failed(.invalid(validationError))
        case .success(let quicklink):
            var editedQuicklinks = quicklinks
            switch target {
            case .new:
                editedQuicklinks.append(quicklink)
            case .existing(let index, let original):
                guard editedQuicklinks.indices.contains(index), editedQuicklinks[index] == original
                else {
                    return .failed(.editedQuicklinkMoved)
                }
                editedQuicklinks[index] = quicklink
            }
            let result = write(editedQuicklinks, replacing: quicklinks)
            if result == .saved { removeErrorMessage = nil }
            return result
        }
    }

    /// Removes the quicklink at `index` of the shown list, and keeps the
    /// reason of a failure in `removeErrorMessage`.
    func remove(at index: Int) -> QuicklinkEditResult {
        let result = removeQuicklink(at: index)
        removeErrorMessage = result.errorMessage
        return result
    }

    private func removeQuicklink(at index: Int) -> QuicklinkEditResult {
        guard case .editable(let quicklinks) = state else { return .failed(.readOnly) }
        guard quicklinks.indices.contains(index) else { return .failed(.fileChangedOnDisk) }
        var editedQuicklinks = quicklinks
        editedQuicklinks.remove(at: index)
        return write(editedQuicklinks, replacing: quicklinks)
    }

    private static func isEdited(at index: Int, by target: QuicklinkEditTarget) -> Bool {
        switch target {
        case .new:
            return false
        case .existing(let editedIndex, _):
            return editedIndex == index
        }
    }

    private func write(
        _ editedQuicklinks: [Quicklink],
        replacing shownQuicklinks: [Quicklink]
    ) -> QuicklinkEditResult {
        let fileResult = store.load()
        guard fileResult == .loaded(shownQuicklinks) else {
            state = Self.makeState(from: fileResult)
            if case .failed = fileResult { return .failed(.readOnly) }
            return .failed(.fileChangedOnDisk)
        }
        do {
            try store.save(editedQuicklinks)
        } catch {
            return .failed(.writeFailed(error.localizedDescription))
        }
        state = .editable(editedQuicklinks)
        return .saved
    }

    private static func makeState(from loadResult: QuicklinkLoadResult) -> QuicklinkEditorState {
        switch loadResult {
        case .loaded(let quicklinks):
            return .editable(quicklinks)
        case .failed(let reason):
            return .readOnly(reason: reason)
        }
    }
}
