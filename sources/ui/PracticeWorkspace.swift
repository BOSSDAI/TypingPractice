import Foundation
import Observation

#if os(macOS)
import AppKit
#endif

enum PracticeSection {
    case practice
    case mistakeBook
    case personalArticles
    case history
}

/// Owns the exercise and controls shared by a single window and its menu commands.
@Observable
final class PracticeWorkspace {
    let mistakeBook: MistakeBook
    let personalLibrary: PersonalLibrary

    private let openStore: () throws -> PracticeStore

    init(open: @escaping () throws -> PracticeStore = { try PracticeStore.openLocal() }) {
        // Both sections use one connection. Failed opens remain retryable.
        var connection: PracticeStore?
        openStore = {
            if let connection { return connection }
            let store = try open()
            connection = store
            return store
        }
        mistakeBook = MistakeBook(open: openStore)
        personalLibrary = PersonalLibrary(open: openStore)
        observeCompletion()
    }

    /// Includes older daily counters in long-term statistics without recreating detail rows.
    func history(period: HistoryPeriod, now: Date = .now) throws -> HistorySummary {
        let store = try openStore()
        let start = period.start(through: now)
        // Reading details archives expired attempts before we query the daily counters.
        let entries = try store.history(since: start, now: now)
        return try HistorySummary(
            entries: entries, archived: store.archivedDays(since: start), period: period, now: now)
    }

    /// A failed background cleanup is retried on the next history read or database open.
    func expireHistoryDetails() {
        try? openStore().archiveExpiredAttempts()
    }

    private(set) var section: PracticeSection = .practice
    var passageDialog: PassageDialog?
    var textSizeStep = 0
    static let textSizeSteps = -3...5

    private(set) var session = PracticeSession(
        passage: Passage(text: PracticeConfiguration.initialPassageText, source: .initial))
    /// Give the editor a new ID on each retry to clear its text and undo history.
    private(set) var attemptID = 0

    private(set) var review: MistakeReviewDraft?

    private enum AttemptState {
        case practicing
        case pending(completedAt: Date)
        case recorded(RecordedBookScore)
    }

    private var attemptState = AttemptState.practicing

    var needsScoreRetry: Bool {
        if case .pending = attemptState { return true }
        return false
    }

    private func observeCompletion() {
        session.onCompletion = { [weak self] completed in
            self?.finishAttempt(completed)
        }
    }

    private func finishAttempt(_ completed: PracticeSession) {
        guard completed === session, case .practicing = attemptState else { return }
        attemptState = .pending(completedAt: .now)
        if completed.characterResults.hasMistakes {
            let draft = MistakeReviewDraft(session: completed)
            review = draft.selections.isEmpty ? nil : draft
        }
        saveAttempt()
    }

    /// Retries only a failed transaction. Reopening the book cannot score an attempt again.
    func saveAttempt() {
        guard case .pending(let completedAt) = attemptState,
            let recorded = mistakeBook.recordCompletedAttempt(session, at: completedAt)
        else { return }
        attemptState = .recorded(recorded)
    }

    /// Closes the review only after SQLite accepts it. A second confirmation is a no-op.
    func confirmReview(_ edited: MistakeReviewDraft) {
        guard passageDialog == .mistakeReview, review?.characters == edited.characters,
            !edited.includedRanges.isEmpty
        else { return }
        if needsScoreRetry { saveAttempt() }
        guard case .recorded(let recorded) = attemptState,
            mistakeBook.applyMistakeReview(edited, replacing: recorded)
        else { return }
        review = nil
        passageDialog = nil
    }

    private func resetAttempt() {
        review = nil
        attemptState = .practicing
        attemptID += 1
    }

    var shuffleTitle: String {
        session.passage.practiceTerms == nil ? "乱序" : "按词乱序"
    }

    var canTogglePause: Bool {
        session.isRunning || session.isPaused
    }

    /// Pauses an active attempt until the user returns and starts typing again.
    func selectSection(_ section: PracticeSection) {
        guard passageDialog == nil, self.section != section else { return }
        #if os(macOS)
        if self.section == .practice, TypingTextView.isComposingInKeyWindow {
            NSSound.beep()
            return
        }
        #endif
        if section != .practice, session.isRunning {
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
        startSession(PracticeSession(passage: Passage(text: passageText, source: .clipboard)))
    }

    /// Starts a fresh attempt without copying the private title or content into history.
    func practiceArticle(_ article: PersonalArticle) {
        startSession(PracticeSession(passage: Passage(personalArticle: article)))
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
        session.onCompletion = nil
        session = newSession
        resetAttempt()
        observeCompletion()
        if session.isCompleted { finishAttempt(session) }
    }

    /// Clears the input and score without changing the current character order.
    func restartAttempt() {
        session.restartAttempt()
        resetAttempt()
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
