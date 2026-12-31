#if os(macOS)
import Foundation
import Testing

@testable import TypingPractice

extension PracticeWorkspace {
    /// Isolates hosted windows and sessions from the user's on-disk book.
    static func forTesting() -> PracticeWorkspace {
        PracticeWorkspace { try MistakeBookStore(path: ":memory:") }
    }
}

@MainActor
struct MistakeBookTests {
    @Test("Manual changes and undo persist without resetting other selections")
    func manualMembership() throws {
        let store = try MistakeBookStore(path: ":memory:")
        let book = MistakeBook { store }
        book.load()
        #expect(book.draft.entries.isEmpty)
        book.add("喜好 喜好 𠮷野家 123 风")
        book.draft.select(book.draft.entries, included: true)
        let original = try store.entries()

        book.remove(["喜好", "风"])
        let afterRemoval = try store.entries()
        book.undoRemoval()

        #expect(original.count == 3)
        #expect(afterRemoval.map(\.text) == ["𠮷野家"])
        #expect(try store.entries() == original)
        #expect(book.draft.selected == ["喜好", "𠮷野家", "风"])
        #expect(!book.draft.canUndo)
    }

    @Test("Adding a previously removed term in another window recovers its stored scores")
    func recoverHiddenScore() throws {
        let store = try MistakeBookStore(path: ":memory:")
        _ = try store.record(["喜好": TermScore(correct: 3, errors: 1)], adding: ["喜好"], at: .now)
        let first = MistakeBook { store }
        first.remove(["喜好"])

        let reopened = MistakeBook { store }
        reopened.add("喜好")

        #expect(reopened.draft.entries.first?.accuracy == 0.75)
        #expect(reopened.draft.entries.first?.attempts == 4)
    }

    @Test("A failed open does not publish a phantom entry and can be retried")
    func retryOpen() throws {
        var unavailable = true
        let book = MistakeBook {
            if unavailable { throw CocoaError(.fileReadNoPermission) }
            return try MistakeBookStore(path: ":memory:")
        }

        #expect(!book.add("山水"))
        #expect(book.failure != nil)
        #expect(book.draft.entries.isEmpty)

        unavailable = false
        #expect(book.add("山水"))
        #expect(book.failure == nil)
        #expect(book.draft.entries.map(\.text) == ["山水"])
    }
}
#endif
