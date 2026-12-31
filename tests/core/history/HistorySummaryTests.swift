import Foundation
import Testing

@testable import TypingPractice

struct HistorySummaryTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func entry(
        on date: Date, strict: Bool, count: Int, correct: Int, seconds: Int
    ) -> HistoryEntry {
        HistoryEntry(
            id: strict ? 1 : 2, completedAt: date,
            attempt: PracticeAttempt(
                source: .editor, title: nil, passageLength: count, isShuffled: false,
                isBackspaceDisabled: strict,
                statistics: PracticeStatistics(
                    elapsedTime: .seconds(seconds), totalKeystrokeCount: count * 2,
                    effectiveKeystrokeCount: correct * 2, backspaceCount: 0,
                    committedCharacterCount: count, correctCharacterCount: correct),
                correctedCount: strict ? 0 : 1, editedBeforeCommitCount: strict ? 0 : 2))
    }

    @Test("Rates use pooled counts and active time, with no speed for an empty day")
    func weightedMetrics() throws {
        let start = try #require(HistoryPeriod.week.start(through: now))
        let rows = [
            entry(on: start, strict: false, count: 20, correct: 10, seconds: 60),
            entry(on: now, strict: true, count: 80, correct: 80, seconds: 120),
            entry(
                on: start.addingTimeInterval(-1), strict: true, count: 20, correct: 20, seconds: 60),
        ]

        let summary = HistorySummary(entries: rows, period: .week, mode: .all, now: now)

        #expect(summary.activeDays == 2)
        #expect(summary.intervals.count == 7)
        #expect(summary.intervals[1].totals.statistics.correctCharactersPerMinute == nil)
        #expect(summary.totals.attempts == 2)
        #expect(summary.totals.statistics.correctCharactersPerMinute == 30)
        #expect(summary.totals.statistics.calculateAccuracy() == 0.9)
        #expect(summary.totals.firstTryAccuracy == 0.87)
    }

    @Test("Filtering uses the recorded rule even when neither attempt used Backspace")
    func filterByRule() {
        let rows = [
            entry(on: now, strict: false, count: 10, correct: 9, seconds: 60),
            entry(on: now, strict: true, count: 20, correct: 15, seconds: 60),
        ]

        let strict = HistorySummary(entries: rows, period: .month, mode: .disabled, now: now)
        let allowed = HistorySummary(entries: rows, period: .month, mode: .allowed, now: now)

        #expect(strict.entries.map(\.id) == [1])
        #expect(allowed.entries.map(\.id) == [2])
        #expect(strict.intervals.count == 30)
        #expect(strict.totals.firstTryAccuracy == 0.75)
    }

    @Test("Long histories roll up by month while retaining the actual number of active days")
    func monthlyTotals() {
        let rows = [now, now.addingTimeInterval(-86400 * 100)].map {
            entry(on: $0, strict: true, count: 5, correct: 5, seconds: 0)
        }

        let summary = HistorySummary(entries: rows, period: .all, mode: .all, now: now)

        #expect(summary.groupsByMonth)
        #expect(summary.activeDays == 2)
        #expect(summary.intervals.reduce(0) { $0 + $1.totals.attempts } == 2)
        #expect(summary.totals.statistics.correctCharactersPerMinute == nil)
    }
}
