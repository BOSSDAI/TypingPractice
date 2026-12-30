#if os(macOS)
import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct MistakeBookDraftTests {
    private let today = Date(timeIntervalSince1970: 1_800_000_000)

    private func draft() -> MistakeBookDraft {
        let old = today.addingTimeInterval(-40 * 86400)
        return MistakeBookDraft(entries: [
            .init(text: "𠮷", added: today, correct: 0, errors: 0, lastPractice: nil),
            .init(text: "喜好", added: today, correct: 7, errors: 3, lastPractice: today),
            .init(text: "喜", added: old, correct: 0, errors: 5, lastPractice: old),
            .init(text: "喜爱", added: old, correct: 9, errors: 0, lastPractice: today),
        ])
    }

    #if DEBUG
    @Test("The sample contains unique terms, valid dates and the full range of scores")
    func sampleCoverage() {
        let entries = MistakeBookExample.makeDraft(now: today).entries

        #expect(entries.count > 120)
        #expect(Set(entries.map(\.id)).count == entries.count)
        #expect(entries.contains { $0.accuracy == nil })
        #expect(entries.contains { $0.accuracy == 0 })
        #expect(entries.contains { $0.accuracy == 1 })
        #expect(entries.allSatisfy { $0.lastPractice.map { $0 <= today } ?? true })
        #expect(
            entries.allSatisfy { entry in
                entry.lastPractice.map { entry.added <= $0 } ?? (entry.attempts == 0)
            })
    }
    #endif

    @Test("All selects only the matching rows while the selected tab recovers hidden picks")
    func selectAcrossSearches() {
        var book = draft()
        book.show(.characters)
        book.select(book.results(), included: true)
        book.show(.phrases)
        book.query = "好"

        book.select(book.results(), included: true)
        book.filter.accuracyBelow = 100
        book.show(.selected)

        #expect(book.results().map(\.id) == ["𠮷", "喜好", "喜"])
        book.query = "喜"
        book.select(book.results(), included: false)
        #expect(book.selectedTerms == ["𠮷"])
        #expect(book.results().isEmpty)
    }

    @Test("A strict accuracy threshold excludes missing scores and combines with dates and counts")
    func filterResults() {
        var book = draft()
        book.filter.accuracyBelow = 70
        book.filter.minimumAttempts = 5
        book.filter.inactiveDays = 7

        #expect(book.results(today: today).map(\.text) == ["喜"])
        book.filter.addedWithinDays = 7
        #expect(book.results(today: today).isEmpty)
        book.filter.unpracticed = true
        #expect(book.results(today: today).map(\.text) == ["𠮷"])
    }

    @Test("Unknown scores stay last in both directions and Shift uses the displayed order")
    func extendAfterSort() {
        var book = draft()
        book.sort(by: .accuracy)
        #expect(book.results().map(\.id) == ["喜", "喜好", "喜爱", "𠮷"])

        book.sort(by: .accuracy)
        let rows = book.results()
        book.toggle("喜爱", in: rows)
        book.toggle("喜", extending: true, in: rows)

        #expect(rows.last?.id == "𠮷")
        #expect(book.selectedTerms == ["喜爱", "喜好", "喜"])
    }

    @Test("Undo keeps terms sharing the same date in their previous order")
    func restoreOriginalPositions() {
        var book = draft()
        let original = book.results()

        book.remove(["𠮷", "喜"])
        book.undoRemoval()

        #expect(book.results() == original)
        #expect(book.selected == ["𠮷", "喜"])
    }

    @Test("Batch addition ignores duplicates, preserves Han forms and restores removed scores")
    func addAndUndo() {
        var book = draft()
        book.select(book.results(), included: true)

        book.remove(["喜", "喜好"])
        book.add("喜 喜，喜爱、風景\n𠮷野家 〇 123 hello", now: today)
        book.undoRemoval()

        #expect(book.entries.count == 7)
        #expect(book.entries.first { $0.text == "喜" }?.errors == 5)
        #expect(book.selected == ["喜好", "喜爱", "𠮷"])
        #expect(book.entries.filter { $0.text == "喜" }.count == 1)
        #expect(!book.canUndo)
    }

    @Test("The minimum error count filters out successes and unpracticed terms")
    func filterByErrors() {
        var book = draft()
        book.filter.minimumErrors = 3

        let rows = book.results()

        #expect(rows.map(\.text) == ["喜好", "喜"])
    }
}
#endif
