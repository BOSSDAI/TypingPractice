#if os(macOS)
import Foundation
import SQLite3
import Testing

@testable import TypingPractice

/// A second connection holds the writer lock only during the operation under test.
@MainActor
struct MistakeBookWriteFailureTests {
    private func withWriterLock(on file: URL, perform: () throws -> Void) throws {
        var connection: OpaquePointer?
        let status = sqlite3_open(file.path, &connection)
        defer { sqlite3_close(connection) }
        try #require(status == SQLITE_OK)
        try #require(sqlite3_exec(connection, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK)
        defer { sqlite3_exec(connection, "ROLLBACK", nil, nil, nil) }

        try perform()
    }

    @Test("A failed review keeps its draft, and retry replaces the automatic score exactly once")
    func retryCollection() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = try PracticeStore(path: file.path)
        let workspace = PracticeWorkspace { store }
        workspace.mistakeBook.add("好")
        workspace.loadPassage("喜好")
        workspace.session.updateCommittedText("喜号")
        workspace.passageDialog = .mistakeReview
        let review = try #require(workspace.review)

        try withWriterLock(on: file) {
            workspace.confirmReview(review)

            #expect(workspace.mistakeBook.failure != nil)
            #expect(workspace.passageDialog == .mistakeReview)
            #expect(workspace.review?.includedTerms == ["喜好"])
            #expect(workspace.mistakeBook.draft.entries.map(\.text) == ["好"])
            let saved = try store.entries()
            #expect(saved.first?.errors == 1)
        }

        workspace.confirmReview(review)
        workspace.confirmReview(review)

        let rows = try store.entries()
        #expect(try store.history().count == 1)
        #expect(workspace.passageDialog == nil)
        #expect(workspace.mistakeBook.failure == nil)
        #expect(rows.first { $0.text == "好" }?.attempts == 0)
        #expect(rows.first { $0.text == "喜好" }?.errors == 1)
    }

    @Test("Retrying an automatic score after contention never increments a counter twice")
    func retryAutomaticScore() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = try PracticeStore(path: file.path)
        let workspace = PracticeWorkspace { store }
        workspace.mistakeBook.add("山水")
        workspace.loadPassage("山水")

        try withWriterLock(on: file) {
            workspace.session.updateCommittedText("山水")

            #expect(workspace.needsScoreRetry)
            let attempts = try store.history()
            #expect(attempts.isEmpty)
            #expect(workspace.mistakeBook.draft.entries.first?.attempts == 0)
        }

        workspace.saveAttempt()
        workspace.saveAttempt()

        let history = try store.history()
        let term = try #require(store.entries().first)
        #expect(!workspace.needsScoreRetry)
        #expect(history.count == 1)
        #expect(workspace.mistakeBook.failure == nil)
        #expect(term.correct == 1)
        #expect(term.lastCorrect == history.first?.completedAt)
    }

    @Test("A failed removal leaves selection, undo history and disk in agreement")
    func keepFailedDeletionVisible() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = try PracticeStore(path: file.path)
        let book = MistakeBook { store }
        book.add("山水")
        book.draft.select(book.draft.entries, included: true)

        try withWriterLock(on: file) { book.remove(["山水"]) }

        #expect(book.failure != nil)
        #expect(!book.draft.canUndo)
        #expect(book.draft.selectedTerms == ["山水"])
        #expect(try store.entries() == book.draft.entries)
    }
}
#endif
