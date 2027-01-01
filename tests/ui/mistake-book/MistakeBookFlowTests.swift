#if os(macOS)
import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct MistakeBookFlowTests {
    @Test("An ordinary completed attempt scores existing terms without collecting new mistakes")
    func scoreExistingTerms() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.mistakeBook.add("喜好 山")
        workspace.loadPassage("喜好喜好，山水")
        workspace.session.updateCommittedText("喜号")
        workspace.session.updateCommittedText("喜号喜好，山谁")

        workspace.selectSection(.mistakeBook)
        workspace.selectSection(.practice)
        workspace.saveAttempt()

        let entries = workspace.mistakeBook.draft.entries
        #expect(entries.count == 2)
        #expect(entries.first { $0.text == "喜好" }?.accuracy == 0.5)
        #expect(entries.first { $0.text == "山" }?.correct == 1)
        #expect(workspace.review?.includedTerms == ["喜好", "山水"])
    }

    @Test("The same outcomes drive review, book scores and first-try history")
    func sharedCharacterResults() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        workspace.mistakeBook.add("清 晨 阳 光")
        workspace.loadPassage("清晨阳光")
        let session = workspace.session
        session.updateCommittedText("清城")
        session.updateCommittedText("清")
        session.recordKeystroke(isBackspace: true, isComposing: true)

        session.updateCommittedText("清晨阳广")

        let results = session.characterResults
        #expect(results.counts == [.correct: 1, .corrected: 1, .editedBeforeCommit: 1, .incorrect: 1])
        let review = try #require(workspace.review)
        #expect(review.highlights == [1: .corrected, 2: .editedBeforeCommit, 3: .incorrect])
        let entries = try store.entries()
        #expect(entries.first { $0.text == "清" }?.correct == 1)
        #expect(Set(entries.filter { $0.errors == 1 }.map(\.text)) == ["晨", "阳", "光"])
        let totals = try workspace.history(period: .all).totals
        #expect(totals.firstTryAccuracy == 0.25)
        #expect(totals.statistics.calculateAccuracy() == 0.75)
    }

    @Test("An unfinished or superseded session cannot add attempts")
    func discardAbandonedSession() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.mistakeBook.add("山 水")
        workspace.loadPassage("山水")
        let old = workspace.session
        old.updateCommittedText("山")

        workspace.loadPassage("山")
        old.updateCommittedText("山水")
        workspace.session.updateCommittedText("山")

        let entries = workspace.mistakeBook.draft.entries
        #expect(entries.first { $0.text == "山" }?.attempts == 1)
        #expect(entries.first { $0.text == "水" }?.attempts == 0)
        #expect(workspace.review == nil)
    }

    @Test("A retry and a shuffled drill are separate attempts and preserve book selection")
    func retryDrill() {
        let workspace = PracticeWorkspace.forTesting()
        let book = workspace.mistakeBook
        book.add("喜好 山")
        book.draft.select(book.draft.entries, included: true)
        workspace.practiceSelectedTerms(book.draft.selectedTerms)
        workspace.session.updateCommittedText("喜号山")
        #expect(workspace.review?.includedTerms == ["喜好"])

        workspace.restartAttempt()
        #expect(workspace.review == nil)
        workspace.session.updateCommittedText("喜好山")
        workspace.shufflePassage()
        workspace.session.updateCommittedText("山喜好")

        #expect(book.draft.selected == ["山", "喜好"])
        #expect(book.draft.entries.first { $0.text == "喜好" }?.correct == 2)
        #expect(book.draft.entries.first { $0.text == "喜好" }?.errors == 1)
        #expect(book.draft.entries.first { $0.text == "山" }?.correct == 3)
        #expect(workspace.review == nil)
    }

    @Test("A failed score can be retried safely with the completed session")
    func retryFailedScore() throws {
        let store = try PracticeStore(path: ":memory:")
        _ = try store.record([:], adding: ["山"], at: .now)
        var available = false
        let workspace = PracticeWorkspace {
            guard available else { throw CocoaError(.fileReadNoPermission) }
            return store
        }
        workspace.loadPassage("山")
        workspace.session.updateCommittedText("山")
        #expect(workspace.needsScoreRetry)

        available = true
        workspace.saveAttempt()
        workspace.saveAttempt()

        #expect(!workspace.needsScoreRetry)
        #expect(try store.entries().first?.attempts == 1)
    }
}
#endif
