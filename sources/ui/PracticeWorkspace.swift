import Observation

enum PracticeSection {
    case practice
    case mistakeBook
}

/// Owns the exercise and controls shared by a single window and its menu commands.
@Observable
final class PracticeWorkspace {
    let mistakeBook: MistakeBook

    init(openBook: @escaping () throws -> MistakeBookStore = { try MistakeBookStore.openLocal() }) {
        mistakeBook = MistakeBook(open: openBook)
    }

    private(set) var section: PracticeSection = .practice
    var passageDialog: PassageDialog?
    var textSizeStep = 0
    static let textSizeSteps = -3...5

    private(set) var session = PracticeSession(
        passageText: PracticeConfiguration.initialPassageText)
    /// Give the editor a new ID on each retry to clear its text and undo history.
    private(set) var attemptID = 0

    var shuffleTitle: String {
        session.passage.practiceTerms == nil ? "乱序" : "按词乱序"
    }

    var canTogglePause: Bool {
        session.isRunning || session.isPaused
    }

    /// Pauses an active attempt until the user returns and starts typing again.
    func selectSection(_ section: PracticeSection) {
        guard passageDialog == nil, self.section != section else { return }
        if section == .mistakeBook, session.isRunning {
            session.togglePause()
        }
        self.section = section
    }

    /// Ignores blank clipboard text so the current exercise stays open.
    ///
    /// - Parameter passageText: The clipboard text before cleaning up line breaks.
    func loadPassage(_ passageText: String) {
        guard !passageText.allSatisfy(\.isWhitespace) else {
            return
        }
        startSession(PracticeSession(passageText: passageText))
    }

    /// Starts a single pass over the selected terms in the book's current sort order.
    func practiceSelectedTerms(_ terms: [String]) {
        guard !terms.isEmpty else { return }
        startSession(PracticeSession(passage: Passage(practiceTerms: terms)))
    }

    /// Replaces the session and resets the editor's text, undo history, and scroll position.
    ///
    /// - Parameter newSession: The session prepared for the newly loaded passage.
    func startSession(_ newSession: PracticeSession) {
        section = .practice
        session = newSession
        attemptID += 1
    }

    /// Clears the input and score without changing the current character order.
    func restartAttempt() {
        session.restartAttempt()
        attemptID += 1
    }

    /// Starts a new exercise with the same passage in a different order.
    func shufflePassage() {
        guard session.passage.canShuffle else { return }
        startSession(PracticeSession(passage: session.passage.shufflingCharacters()))
    }

    /// Returns to the source text and clears the shuffled attempt.
    func restoreOriginalOrder() {
        guard session.passage.isShuffled else { return }
        startSession(PracticeSession(passage: session.passage.restoringOriginalOrder()))
    }
}
