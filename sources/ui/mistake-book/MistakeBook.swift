import Foundation
import Observation

/// Owns one window's persisted book and its transient filters, selection and undo history.
@Observable
final class MistakeBook {
    var draft = MistakeBookDraft(entries: [])
    var failure: String?
    @ObservationIgnored private var store: MistakeBookStore?
    @ObservationIgnored private var index = MistakeBookIndex(terms: [])
    private let open: () throws -> MistakeBookStore

    init(open: @escaping () throws -> MistakeBookStore) {
        self.open = open
    }

    /// Opens the book once. A failed open can be retried without replacing the window.
    func load() {
        perform { _ in }
    }

    /// Updates active terms once per completed exercise, independently of opening the review.
    /// A missing result means the transaction failed and can safely be retried.
    func score(_ session: PracticeSession, at date: Date) -> Set<Range<Int>>? {
        var recorded: Set<Range<Int>>?
        perform { store in
            let score = index.score(session)
            let rows = try store.record(score.totals, at: date)
            draft.refreshScores(from: rows)
            recorded = score.occurrences
        }
        return recorded
    }

    /// Commits only accepted occurrences. Repeated terms share a row but keep distinct scores.
    func collect(
        _ review: MistakeReviewDraft, alreadyScored: Set<Range<Int>>, completedAt: Date
    ) -> Bool {
        let ranges = review.includedRanges
        guard !ranges.isEmpty else { return false }
        return perform { store in
            var totals: [String: TermScore] = [:]
            var terms: [String] = []
            for range in ranges {
                let text = String(review.characters[range])
                if totals[text] == nil {
                    terms.append(text)
                    totals[text] = TermScore()
                }
                if !alreadyScored.contains(range) {
                    totals[text, default: TermScore()].errors += 1
                }
            }
            let addedAt = Date.now
            let rows = try store.record(
                totals, adding: terms, at: completedAt, addedAt: addedAt)
            draft.addReviewedTerms(terms, now: addedAt)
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
    private func perform(_ action: (MistakeBookStore) throws -> Void) -> Bool {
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
            failure = store == nil ? "无法打开本机错题本，请检查存储空间和访问权限。" : "本次修改未保存，请重试。"
            return false
        }
    }
}
