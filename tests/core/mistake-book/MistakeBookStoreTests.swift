import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct MistakeBookStoreTests {
    private let date = Date(timeIntervalSince1970: 1_800_000_000.123)

    private func row(_ text: String) -> MistakeBookEntry {
        MistakeBookEntry(text: text, added: date, correct: 0, errors: 0, lastPractice: nil)
    }

    @Test("A fresh connection reads persisted active terms with their original timestamps")
    func reopenBook() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let entries = [row("喜好"), row("𠮷"), row("風景")]
        do {
            let store = try MistakeBookStore(path: file.path)
            _ = try store.updateMembership(adding: entries, removing: [])
            _ = try store.updateMembership(adding: [], removing: ["𠮷"])
        }

        let reopened = try MistakeBookStore(path: file.path)
        let active = try reopened.entries()

        #expect(active == [entries[0], entries[2]])
    }

    @Test("Repeated adds leave active dates intact, but re-adding a removed term updates its date")
    func restoreMembership() throws {
        let store = try MistakeBookStore(path: ":memory:")
        var later = row("喜好")
        later.added.addTimeInterval(60)
        _ = try store.updateMembership(adding: [row("喜好")], removing: [])

        let duplicate = try store.updateMembership(adding: [later], removing: [])
        let removed = try store.updateMembership(adding: [], removing: ["喜好"])
        let restored = try store.updateMembership(adding: [later], removing: [])

        #expect(duplicate == [row("喜好")])
        #expect(removed.isEmpty)
        #expect(restored == [later])
    }

    @Test("A rejected row rolls the entire batch back and the connection remains usable")
    func rollback() throws {
        let store = try MistakeBookStore(path: ":memory:")

        #expect(throws: MistakeBookSchema.SchemaError.self) {
            try store.updateMembership(adding: [row("甲"), row("")], removing: [])
        }

        #expect(try store.entries().isEmpty)
        #expect(try store.updateMembership(adding: [row("乙")], removing: []) == [row("乙")])
    }

    @Test("A review adds once, retries update scores and removal preserves both counters")
    func updateScores() throws {
        let store = try MistakeBookStore(path: ":memory:")
        let first = try store.record(
            ["喜好": TermScore(errors: 2)], adding: ["喜好", "喜好"], at: date)
        let next = date.addingTimeInterval(90)
        let practice = try store.record(
            ["喜好": TermScore(correct: 1), "陌生": TermScore(errors: 1)], at: next)

        _ = try store.updateMembership(adding: [], removing: ["喜好"])
        let hidden = try store.record(["喜好": TermScore(errors: 1)], at: next)
        let restored = try store.updateMembership(adding: [row("喜好")], removing: [])

        #expect(first.count == 1)
        #expect(first.first?.lastPractice == date)
        #expect(practice.count == 1)
        #expect(practice.first?.correct == 1)
        #expect(practice.first?.errors == 2)
        #expect(practice.first?.lastPractice == next)
        #expect(hidden.isEmpty)
        #expect(restored == practice)
    }

    @Test("Revising an automatic match restores both prior practice dates and counts")
    func reviseScores() throws {
        let store = try MistakeBookStore(path: ":memory:")
        _ = try store.record(["好": TermScore(correct: 2)], adding: ["好"], at: date)
        let earlier = try store.record(["好": TermScore(errors: 3)], at: date.addingTimeInterval(10))
        let previous = try #require(earlier.first)
        let end = date.addingTimeInterval(30)
        var score = MistakeBookScore()
        score.record("好", at: 0..<1, isError: true)
        score.record("好", at: 2..<3, isError: false)
        _ = try store.record(score.totals, at: end)
        let recorded = RecordedBookScore(score: score, previous: ["好": previous])

        _ = try store.record(["好": TermScore()], at: end, replacing: recorded)

        #expect(try store.entries() == earlier)
    }

    @Test("If scoring fails, neither a new membership nor a partial score can be committed")
    func rollbackScores() throws {
        let store = try MistakeBookStore(path: ":memory:")

        #expect(throws: MistakeBookSchema.SchemaError.self) {
            try store.record(
                ["甲": TermScore(correct: 1), "乙": TermScore(errors: -1)],
                adding: ["甲", "乙"], at: date)
        }

        #expect(try store.entries().isEmpty)
    }
}
