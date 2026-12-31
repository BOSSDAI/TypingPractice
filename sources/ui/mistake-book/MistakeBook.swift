import Foundation
import Observation

/// Owns one window's persisted book and its transient filters, selection and undo history.
@Observable
final class MistakeBook {
    var draft = MistakeBookDraft(entries: [])
    var failure: String?
    @ObservationIgnored private var store: PracticeStore?
    @ObservationIgnored private var index = MistakeBookIndex(terms: [])
    private let open: () throws -> PracticeStore

    init(open: @escaping () throws -> PracticeStore) {
        self.open = open
    }

    /// Opens the book once. A failed open can be retried without replacing the window.
    func load() {
        perform { _ in }
    }

    /// Saves the history row and updates active terms independently of opening the review.
    /// A missing result means the transaction failed and can safely be retried.
    func score(_ session: PracticeSession, at date: Date) -> RecordedBookScore? {
        guard session.isCompleted else { return nil }
        var recorded: RecordedBookScore?
        perform { store in
            let score = index.score(session)
            let counts = PassageHighlighter.counts(in: session)
            let attempt = PracticeAttempt(
                source: session.passage.source, title: session.passage.metadata?.title,
                passageLength: session.passageCharacterCount, isShuffled: session.passage.isShuffled,
                isBackspaceDisabled: session.isBackspaceDisabled,
                statistics: session.makeStatisticsSnapshot(),
                correctedCount: counts[.corrected, default: 0],
                editedBeforeCommitCount: counts[.editedBeforeCommit, default: 0])
            let rows = try store.record(score.totals, at: date, attempt: attempt)
            let previous = draft.refreshScores(from: rows)
            recorded = RecordedBookScore(score: score, previous: previous)
        }
        return recorded
    }

    /// Commits only accepted occurrences. Repeated terms share a row but keep distinct scores.
    func collect(
        _ review: MistakeReviewDraft, replacing recorded: RecordedBookScore, completedAt: Date
    ) -> Bool {
        let terms = review.includedTerms
        guard !terms.isEmpty else { return false }
        return perform { store in
            let totals = review.revisedTotals(replacing: recorded.score)
            let addedAt = Date.now
            var seen = Set<String>()
            let uniqueTerms = terms.filter { seen.insert($0).inserted }
            let rows = try store.record(
                totals, adding: uniqueTerms, at: completedAt, addedAt: addedAt, replacing: recorded)
            draft.addReviewedTerms(uniqueTerms, now: addedAt)
            draft.refreshScores(from: rows)
            rebuildIndex()
        }
    }

    /// Adds a manual batch without giving unpracticed terms a score.
    @discardableResult
    func add(_ input: String) -> Bool {
        changeMembership { $0.add(input) }
    }

    /// Removes active memberships without erasing statistics.
    func remove(_ terms: Set<String>) {
        changeMembership { $0.remove(terms) }
    }

    /// Restores the batch and its previous addition dates in the same transaction.
    func undoRemoval() {
        changeMembership { $0.undoRemoval() }
    }

    @discardableResult
    private func changeMembership(_ edit: (inout MistakeBookDraft) -> Void) -> Bool {
        perform { store in
            var candidate = draft
            edit(&candidate)
            let before = Set(draft.entries.map(\.id))
            let after = candidate.entries
            let added = after.filter { !before.contains($0.id) }
            let removed = before.subtracting(after.map(\.id))
            guard !added.isEmpty || !removed.isEmpty else { return }
            let rows = try store.updateMembership(adding: added, removing: removed)
            candidate.refreshScores(from: rows)
            draft = candidate
            rebuildIndex()
        }
    }

    private func rebuildIndex() {
        index = MistakeBookIndex(terms: draft.entries.map(\.text))
    }

    @discardableResult
    private func perform(_ action: (PracticeStore) throws -> Void) -> Bool {
        do {
            if store == nil {
                let connection = try open()
                draft = MistakeBookDraft(entries: try connection.entries())
                rebuildIndex()
                store = connection
            }
            guard let store else { return false }
            try action(store)
            failure = nil
            return true
        } catch {
            failure = store == nil ? "无法打开本机练习数据库，请检查存储空间和访问权限。" : "本次修改未保存，请重试。"
            return false
        }
    }
}
