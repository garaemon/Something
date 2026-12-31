import Foundation

/// A change to a task that Emacs makes, so that the repeaters, the logging, and
/// the hooks of the user's Org configuration apply.
enum OrgTaskChange: CaseIterable {
    case markDone
    case moveToTomorrow
    case cancel

    /// The title of the action in the launcher.
    var actionTitle: String {
        switch self {
        case .markDone: "Mark as Done"
        case .moveToTomorrow: "Move to Tomorrow"
        case .cancel: "Mark as Cancelled"
        }
    }

    /// The Emacs Lisp expression that makes the change and saves the file. It
    /// returns one of the symbols of `OrgTaskChangeOutcome`, or signals an error
    /// and changes nothing when the heading is not found.
    func makeExpression(for task: OrgTask, now: Date, calendar: Calendar) -> String {
        Self.makeExpression(
            file: Self.quote(task.location.fileURL.path),
            line: task.location.lineNumber,
            heading: Self.quote(task.headingLine),
            change: makeForm(now: now, calendar: calendar)
        )
    }

    private func makeForm(now: Date, calendar: Calendar) -> String {
        switch self {
        case .markDone:
            return Self.makeTodoForm(state: "'done")
        case .cancel:
            // The spelling differs, such as CANCELED, and a file may lack it.
            return Self.makeTodoForm(
                state: """
                    (or (seq-find (lambda (word) (string-prefix-p "CANCEL" word))
                                  org-done-keywords)
                        (error "The file has no CANCELLED keyword"))
                    """
            )
        case .moveToTomorrow:
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            let day = calendar.dateComponents([.year, .month, .day], from: tomorrow)
            let date = String(
                format: "%04d-%02d-%02d",
                day.year ?? 0,
                day.month ?? 0,
                day.day ?? 0
            )
            // org-schedule keeps the repeater but drops the time of day.
            return """
                (let ((something--old (or (org-entry-get (point) "SCHEDULED") "")))
                  (org-schedule nil (concat "\(date)"
                    (when (string-match \(Self.timePattern) something--old)
                      (match-string 0 something--old)))))
                """
        }
    }

    // Org only shows a message when an open subtask blocks the change.
    private static func makeTodoForm(state: String) -> String {
        """
        (let ((something--tick (buffer-chars-modified-tick)))
          (org-todo \(state))
          (when (= something--tick (buffer-chars-modified-tick))
            (error "Org blocked the change, for example for an open subtask")))
        """
    }

    private static let timePattern =
        #"" [0-9]\\{1,2\\}:[0-9]\\{2\\}\\(-[0-9]\\{1,2\\}:[0-9]\\{2\\}\\)?""#

    // `emacsclient --eval` binds dynamically, so the prefix keeps the variables
    // away from those of the hooks.
    //
    // - inhibit-interaction turns a prompt, which would block Emacs, into an
    //   error.
    // - A buffer without edits is read again when the file changed on disk, for
    //   example by a capture.
    // - A buffer with edits of the user is changed but not saved.
    // - Org adds log entries after the command, which would be after the save.
    //   A log entry that asks for a note is left to Emacs.
    private static func makeExpression(
        file: String,
        line: Int,
        heading: String,
        change: String
    ) -> String {
        #"""
        (let* ((inhibit-interaction t)
               (something--file \#(file))
               (something--heading \#(heading))
               (something--buffer (find-buffer-visiting something--file))
               (something--edited
                (and something--buffer (buffer-modified-p something--buffer))))
          (require 'org)
          (unless (file-exists-p something--file) (error "The file no longer exists"))
          (when (and something--buffer
                     (not (verify-visited-file-modtime something--buffer)))
            (when something--edited
              (error "The file changed on disk, and its buffer has unsaved edits"))
            (with-current-buffer something--buffer (revert-buffer t t t)))
          (with-current-buffer (or something--buffer
                                   (find-file-noselect something--file t))
            (unless (derived-mode-p 'org-mode) (error "The buffer is not in Org mode"))
            (org-with-wide-buffer
             (goto-char (point-min))
             (forward-line (1- \#(line)))
             (unless (equal something--heading
                            (buffer-substring-no-properties
                             (line-beginning-position) (line-end-position)))
               (let ((something--regexp
                      (concat "^" (regexp-quote something--heading) "$"))
                     (case-fold-search nil))
                 (goto-char (point-min))
                 (unless (re-search-forward something--regexp nil t)
                   (error "The heading changed or is gone"))
                 (when (save-excursion (re-search-forward something--regexp nil t))
                   (error "The file has several headings like this one"))
                 (beginning-of-line)))
             \#(change)
             (when (and (memq 'org-add-log-note (default-value 'post-command-hook))
                        (not (eq org-log-note-how 'note)))
               (save-window-excursion (save-current-buffer (org-add-log-note)))))
            (if something--edited 'unsaved (save-buffer) 'saved)))
        """#
    }

    /// `text` as an Emacs Lisp string of ASCII characters only, because Emacs
    /// may decode the command line with another coding system than UTF-8.
    static func quote(_ text: String) -> String {
        let characters = text.unicodeScalars.map { scalar in
            switch scalar {
            case "\"", "\\": "\\\(scalar)"
            case " "..."~": String(scalar)
            default: String(format: "\\U%08X", scalar.value)
            }
        }
        return "\"\(characters.joined())\""
    }
}

/// What Emacs did with a change.
enum OrgTaskChangeOutcome: Equatable {
    /// The file on disk holds the change.
    case saved
    /// The buffer had edits of the user, so the change waits there for a save.
    case unsaved
    /// Nothing changed, or Emacs stopped before the save. Holds the reason.
    case failed(String)

    /// Reads what `emacsclient --eval` printed.
    init(exitStatus: Int32, output: String) {
        let text = output.trimmingCharacters(in: .whitespacesAndNewlines)
        switch (exitStatus, text) {
        case (0, "saved"): self = .saved
        case (0, "unsaved"): self = .unsaved
        default:
            let reason = text.replacingOccurrences(of: "*ERROR*: ", with: "")
            self = .failed(reason.isEmpty ? "Emacs did not answer" : reason)
        }
    }
}
