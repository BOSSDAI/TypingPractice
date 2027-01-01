#if os(macOS)
import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct MistakeCollectionTests {
    @Test("Cancel keeps the completed attempt and only accepted occurrences enter the book")
    func collectEditedReview() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        workspace.loadPassage("喜好，喜好，喜好，山水。")
        workspace.session.updateCommittedText("喜号，喜号，喜号，山谁。")
        workspace.passageDialog = .mistakeReview
        var review = try #require(workspace.review)
        workspace.passageDialog = nil
        workspace.confirmReview(review)
        #expect(try store.entries().isEmpty)

        workspace.passageDialog = .mistakeReview
        review.toggle(3)
        review.apply(review.resizing(9, edge: .left, to: 10))
        workspace.confirmReview(review)
        workspace.confirmReview(review)

        let entries = try store.entries()
        #expect(entries.map(\.text) == ["喜好", "水"])
        #expect(entries.map(\.errors) == [2, 1])
        #expect(workspace.review == nil)
        #expect(workspace.passageDialog == nil)
        #expect(workspace.session.isCompleted)
        #expect(workspace.mistakeBook.draft.entries == entries)
    }

    @Test("Mode filtering and manual splitting persist only the final choices")
    func splitAndFilter() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("喜好风景")
        workspace.session.recordKeystroke(isBackspace: true, isComposing: true)
        workspace.session.updateCommittedText("喜好")
        workspace.session.updateCommittedText("喜好丰井")
        workspace.passageDialog = .mistakeReview
        var review = try #require(workspace.review)

        review.enabledModes = [.incorrect]
        review.split(2, at: 3)
        workspace.confirmReview(review)

        #expect(workspace.mistakeBook.draft.entries.map(\.text) == ["风", "景"])
    }

    @Test("Reopening, drilling and collecting an already counted word never doubles its errors")
    func practiceCollectedWord() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            let workspace = PracticeWorkspace { try PracticeStore(path: file.path) }
            workspace.loadPassage("喜好")
            workspace.session.updateCommittedText("喜号")
            workspace.passageDialog = .mistakeReview
            let review = try #require(workspace.review)
            workspace.confirmReview(review)
        }
        let next = PracticeWorkspace { try PracticeStore(path: file.path) }
        let book = next.mistakeBook
        book.load()
        book.draft.select(book.draft.entries, included: true)
        next.practiceSelectedTerms(book.draft.selectedTerms)
        next.session.updateCommittedText("洗号")
        next.passageDialog = .mistakeReview
        let review = try #require(next.review)

        next.confirmReview(review)
        next.restartAttempt()
        next.session.updateCommittedText("喜好")

        let entry = try #require(book.draft.entries.first)
        #expect(book.draft.entries.count == 1)
        #expect(entry.text == "喜好")
        #expect(entry.errors == 2)
        #expect(entry.correct == 1)
        #expect(entry.lastPractice != nil)
    }

    @Test("Confirming a phrase supersedes its characters only where the selected phrase occurred")
    func replaceOverlappingCharacters() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        workspace.mistakeBook.add("喜 好")
        workspace.loadPassage("喜好，好")
        workspace.session.updateCommittedText("喜号")
        workspace.session.updateCommittedText("喜号，好")
        let review = try #require(workspace.review)
        workspace.passageDialog = .mistakeReview

        workspace.confirmReview(review)

        let entries = try store.entries()
        let first = try #require(entries.first { $0.text == "喜" })
        let second = try #require(entries.first { $0.text == "好" })
        #expect(first.attempts == 0)
        #expect(first.lastPractice == nil)
        #expect(second.correct == 1)
        #expect(second.errors == 0)
        #expect(second.lastError == nil)
        #expect(entries.first { $0.text == "喜好" }?.errors == 1)
    }

    @Test("Reviewing a phrase also reverses the score of a character removed after completion")
    func removedBeforeReview() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        let book = workspace.mistakeBook
        book.add("好")
        workspace.loadPassage("喜好")
        workspace.session.updateCommittedText("喜号")
        let review = try #require(workspace.review)
        try #require(book.draft.entries.first?.errors == 1)
        book.remove(["好"])
        workspace.passageDialog = .mistakeReview

        workspace.confirmReview(review)

        let rows = try store.entries()
        #expect(rows.map(\.text) == ["喜好"])
        #expect(rows.first?.errors == 1)
        #expect(try store.history().count == 1)

        book.undoRemoval()

        let restored = try #require(book.draft.entries.first { $0.text == "好" })
        #expect(restored.attempts == 0)
        #expect(restored.lastPractice == nil)
        #expect(try store.entries().first { $0.text == "好" } == restored)
    }

    @Test("Splitting a known word leaves no extra error on the original word")
    func splitKnownPhrase() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.mistakeBook.add("喜好")
        workspace.loadPassage("喜好")
        workspace.session.updateCommittedText("洗号")
        var review = try #require(workspace.review)
        workspace.passageDialog = .mistakeReview

        review.split(0, at: 1)
        workspace.confirmReview(review)

        let rows = workspace.mistakeBook.draft.entries
        #expect(rows.first { $0.text == "喜好" }?.attempts == 0)
        #expect(rows.first { $0.text == "喜" }?.errors == 1)
        #expect(rows.first { $0.text == "好" }?.errors == 1)
    }

    @Test("Merging two repeated single terms removes both original errors in one update")
    func mergeRepeatedCharacters() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.mistakeBook.add("人")
        workspace.loadPassage("人人")
        workspace.session.updateCommittedText("仁")
        workspace.session.updateCommittedText("仁任")
        var review = try #require(workspace.review)
        workspace.passageDialog = .mistakeReview

        review.apply(review.resizing(0, edge: .right, to: 2))
        workspace.confirmReview(review)

        let rows = workspace.mistakeBook.draft.entries
        #expect(rows.first { $0.text == "人人" }?.errors == 1)
        #expect(rows.first { $0.text == "人" }?.attempts == 0)
    }

    @Test("Excluding all terms cannot close the review or change membership")
    func ignoreEmptyReview() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("山水")
        workspace.session.updateCommittedText("山谁")
        workspace.passageDialog = .mistakeReview
        var draft = try #require(workspace.review)
        draft.enabledModes.removeAll()

        workspace.confirmReview(draft)

        #expect(workspace.passageDialog == .mistakeReview)
        #expect(workspace.mistakeBook.draft.entries.isEmpty)
    }
}
#endif
