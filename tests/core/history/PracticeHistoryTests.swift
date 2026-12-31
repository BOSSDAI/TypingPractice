import Foundation
import Testing

@testable import TypingPractice

@MainActor
struct PracticeHistoryTests {
    @Test("Partial attempts are discarded and completed retries remain separate after reopening")
    func persistResults() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let workspace = PracticeWorkspace { try PracticeStore(path: url.path) }
        workspace.loadPassage("买苹果")
        workspace.session.updateCommittedText("买")
        workspace.restartAttempt()
        workspace.session.setBackspaceDisabled(true)
        let start = ContinuousClock.now
        workspace.session.recordKeystroke(at: start)
        workspace.session.togglePause(at: start + .seconds(2))
        workspace.session.togglePause(at: start + .seconds(12))
        workspace.session.updateCommittedText("买苹果", at: start + .seconds(15))
        workspace.saveAttempt()

        workspace.restartAttempt()
        workspace.session.setBackspaceDisabled(false)
        workspace.session.updateCommittedText("买评")
        workspace.session.updateCommittedText("买苹果。")

        let rows = try PracticeStore(path: url.path).history()
        try #require(rows.count == 2)
        let first = rows[1].attempt
        #expect(first.isBackspaceDisabled)
        #expect(first.source == .clipboard)
        #expect(first.title == nil)
        #expect(first.statistics.elapsedTime == .seconds(5))
        #expect(first.statistics.totalKeystrokeCount == 1)
        #expect(first.statistics.effectiveKeystrokeCount == 1)
        let second = rows[0].attempt
        #expect(!second.isBackspaceDisabled)
        #expect(second.passageLength == 3)
        #expect(second.statistics.committedCharacterCount == 4)
        #expect(second.statistics.correctCharacterCount == 3)
        #expect(second.correctedCount == 1)
        #expect(second.statistics.errorCount == 1)
    }

    @Test("A shuffled drill records the editing counts and its origin without the terms")
    func shuffledDrill() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        workspace.practiceSelectedTerms(["清晨", "雨"])
        workspace.shufflePassage()
        let session = workspace.session

        session.recordKeystroke()
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.recordKeystroke()
        session.updateCommittedText(session.passage.text)

        let row = try #require(store.history().first)
        #expect(row.attempt.source == .mistakeBook)
        #expect(row.attempt.isShuffled)
        #expect(row.attempt.title == nil)
        #expect(row.attempt.editedBeforeCommitCount == 3)
        #expect(row.attempt.statistics.backspaceCount == 1)
    }

    @Test("Date bounds include midnight and timestamps have a deterministic tie breaker")
    func filterByTime() throws {
        let store = try PracticeStore(path: ":memory:")
        let instant = Date(timeIntervalSince1970: 1_800_000_000)
        let attempt = PracticeAttempt(
            source: .online, title: "春晓", passageLength: 1, isShuffled: false,
            isBackspaceDisabled: false,
            statistics: PracticeStatistics(
                elapsedTime: .seconds(1), totalKeystrokeCount: 2, effectiveKeystrokeCount: 2,
                backspaceCount: 0, committedCharacterCount: 1, correctCharacterCount: 1),
            correctedCount: 0, editedBeforeCommitCount: 0)

        try store.insert(attempt, completedAt: instant.addingTimeInterval(-0.001))
        try store.insert(attempt, completedAt: instant)
        try store.insert(attempt, completedAt: instant)

        let rows = try store.history(since: instant, now: instant)
        #expect(rows.map(\.id) == [3, 2])
        #expect(rows.first?.attempt.title == "春晓")
    }
}
