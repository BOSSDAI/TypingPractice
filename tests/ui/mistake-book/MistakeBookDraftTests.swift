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
        book.filter.accuracy.maximum = 99
        book.show(.selected)

        #expect(book.results().map(\.id) == ["𠮷", "喜好", "喜"])
        book.query = "喜"
        book.select(book.results(), included: false)
        #expect(book.selectedTerms == ["𠮷"])
        #expect(book.results().isEmpty)
    }

    @Test("An accuracy range excludes missing scores and combines with dates and counts")
    func filterResults() {
        var book = draft()
        book.filter.accuracy.maximum = 70
        book.filter.attempts.minimum = 5
        book.filter.inactiveDays.minimum = 7

        #expect(book.results(today: today).map(\.text) == ["喜"])
        book.filter.daysSinceAdded.maximum = 6
        #expect(book.results(today: today).isEmpty)
    }

    @Test("Zero attempts selects only unpracticed terms and respects other filters")
    func zeroAttempts() {
        var book = draft()
        book.filter.attempts.maximum = 0

        let unpracticed = book.results(today: today)
        book.filter.errors.minimum = 1
        let withErrors = book.results(today: today)

        #expect(unpracticed.map(\.text) == ["𠮷"])
        #expect(withErrors.isEmpty)
    }

    @Test("A missing maximum accepts large counts, but an explicit zero matches only zero")
    func countBounds() {
        var book = draft()
        book.filter.errors.maximum = 0
        let unbounded = MistakeBookDraft.FilterRange(minimum: 100_000)

        let rows = book.results(today: today)

        #expect(rows.map(\.text) == ["𠮷", "喜爱"])
        #expect(unbounded.contains(Int.max))
        #expect(!unbounded.contains(99_999))
        #expect(book.hasFilters)
    }

    @Test("Both bounds apply to attempts and errors, including the endpoints")
    func pairedCounts() {
        var book = draft()
        book.filter.attempts = .init(minimum: 5, maximum: 10)
        book.filter.errors = .init(minimum: 3, maximum: 5)

        let matches = book.results(today: today)
        book.filter.attempts.maximum = 9
        let narrowed = book.results(today: today)

        #expect(matches.map(\.text) == ["喜好", "喜"])
        #expect(narrowed.map(\.text) == ["喜"])
    }

    @Test(
        "A percentage range includes both endpoints and excludes missing scores",
        arguments: [
            (0, 0, ["喜"]), (0, 70, ["喜好", "喜"]), (70, 70, ["喜好"]),
            (70, nil, ["喜好", "喜爱"]), (100, nil, ["喜爱"]),
        ] as [(Int, Int?, [String])])
    func accuracyBounds(minimum: Int, maximum: Int?, expected: [String]) {
        var book = draft()
        book.filter.accuracy = .init(minimum: minimum, maximum: maximum)

        let rows = book.results(today: today)

        #expect(rows.map(\.text) == expected)
    }

    @Test("Percentage bounds use the score before display rounding")
    func fractionalAccuracy() {
        let range = MistakeBookDraft.FilterRange(minimum: 29, maximum: 57)

        #expect(range.containsAccuracy(0.29))
        #expect(range.containsAccuracy(0.57))
        #expect(!range.containsAccuracy(0.2899))
        #expect(!range.containsAccuracy(0.5701))
    }

    @Test("Both age ranges count calendar days from midnight, with today as zero")
    func dayBounds() {
        let midnight = Calendar.current.startOfDay(for: today)
        let yesterday = midnight.addingTimeInterval(-1)
        var book = MistakeBookDraft(entries: [
            .init(text: "甲", added: yesterday, correct: 1, errors: 0, lastPractice: midnight),
            .init(text: "乙", added: yesterday, correct: 1, errors: 0, lastPractice: yesterday),
            .init(text: "丙", added: midnight, correct: 1, errors: 0, lastPractice: midnight),
        ])
        book.filter.daysSinceAdded = .init(minimum: 1, maximum: 1)
        book.filter.inactiveDays.maximum = 0

        let rows = book.results(today: today)

        #expect(rows.map(\.text) == ["甲"])
    }

    @Test("Yesterday includes every hour on short and long days", arguments: [(3, 10), (11, 3)])
    func daylightSavingBoundaries(month: Int, day: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let yesterday = try #require(
            calendar.date(from: DateComponents(year: 2024, month: month, day: day)))
        let today = try #require(calendar.date(byAdding: .day, value: 1, to: yesterday))
        let before = yesterday.addingTimeInterval(-1)
        let last = today.addingTimeInterval(-1)
        var book = MistakeBookDraft(entries: [
            .init(text: "甲", added: before, correct: 1, errors: 0, lastPractice: yesterday),
            .init(text: "乙", added: yesterday, correct: 1, errors: 0, lastPractice: last),
            .init(text: "丙", added: last, correct: 1, errors: 0, lastPractice: last),
            .init(text: "丁", added: last, correct: 1, errors: 0, lastPractice: today),
        ])
        book.filter.daysSinceAdded = .init(minimum: 1, maximum: 1)
        book.filter.inactiveDays = .init(minimum: 1, maximum: 1)

        let rows = book.results(today: today, calendar: calendar)

        #expect(rows.map(\.text) == ["丙", "乙"])
    }

    @Test("Extreme day bounds cannot overflow or turn an explicit maximum into infinity")
    func extremeDayBounds() {
        var book = draft()
        book.filter.inactiveDays.maximum = Int.max

        let practiced = book.results(today: today)
        book.filter.daysSinceAdded.minimum = Int.max
        let ancient = book.results(today: today)

        #expect(practiced.map(\.text) == ["喜好", "喜", "喜爱"])
        #expect(ancient.isEmpty)
    }

    @Test("An upper bound on days since practice requires a practice date")
    func missingPracticeDate() {
        var book = draft()
        book.filter.inactiveDays.minimum = 1

        let withoutMaximum = book.results(today: today)
        book.filter.inactiveDays.maximum = 50
        let withMaximum = book.results(today: today)

        #expect(withoutMaximum.map(\.text) == ["𠮷", "喜"])
        #expect(withMaximum.map(\.text) == ["喜"])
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
        book.filter.errors.minimum = 3

        let rows = book.results()

        #expect(rows.map(\.text) == ["喜好", "喜"])
    }
}
#endif
