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
}
