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

        let summary = HistorySummary(entries: rows, period: .week, now: now)

        #expect(summary.activeDays == 2)
        #expect(summary.intervals.count == 7)
        #expect(summary.intervals[1].totals.statistics.correctCharactersPerMinute == nil)
        #expect(summary.totals.attempts == 2)
        #expect(summary.totals.statistics.correctCharactersPerMinute == 30)
        #expect(summary.totals.statistics.calculateAccuracy() == 0.9)
        #expect(summary.totals.firstTryAccuracy == 0.87)
    }

    @Test("Both editing modes contribute to the same totals")
    func combineEditingModes() {
        let rows = [
            entry(on: now, strict: false, count: 10, correct: 9, seconds: 60),
            entry(on: now, strict: true, count: 20, correct: 15, seconds: 60),
        ]

        let summary = HistorySummary(entries: rows, period: .month, now: now)

        #expect(summary.entries.map(\.id) == [2, 1])
        #expect(summary.intervals.count == 30)
        #expect(summary.totals.firstTryAccuracy == 0.7)
        #expect(summary.totals.statistics.keystrokeEfficiency == 0.8)
        #expect(summary.activity.days.last?.characters == 30)
    }

    @Test("Long histories roll up by month while retaining the actual number of active days")
    func monthlyTotals() {
        let rows = [now, now.addingTimeInterval(-86400 * 100)].map {
            entry(on: $0, strict: true, count: 5, correct: 5, seconds: 0)
        }

        let summary = HistorySummary(entries: rows, period: .all, now: now)

        #expect(summary.groupsByMonth)
        #expect(summary.activeDays == 2)
        #expect(summary.intervals.reduce(0) { $0 + $1.totals.attempts } == 2)
        #expect(summary.totals.statistics.correctCharactersPerMinute == nil)
    }

    @Test(
        "Every panel uses the same local start date, including leap day and archived practice",
        arguments: [(HistoryPeriod.week, 7), (.month, 30), (.threeMonths, 90), (.year, 366)])
    func selectedRange(period: HistoryPeriod, days: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let today = try #require(calendar.date(from: DateComponents(year: 2024, month: 5, day: 29)))
        let first = try #require(calendar.date(byAdding: .day, value: 1 - days, to: today))
        let current = entry(on: today, strict: false, count: 20, correct: 18, seconds: 30)
        let old = entry(
            on: first.addingTimeInterval(-1), strict: true, count: 40, correct: 40, seconds: 5)
        let archived = PracticeDay(
            start: first, isBackspaceDisabled: true, attempts: 1,
            statistics: old.attempt.statistics, corrections: 0)

        let summary = HistorySummary(
            entries: [old, current], archived: [archived], period: period,
            now: today, calendar: calendar)

        #expect(summary.entries.map(\.id) == [current.id])
        #expect(summary.activity.days.count == days)
        #expect(summary.activity.days.first?.date == first)
        #expect(summary.activity.days.last?.date == today)
        #expect(summary.activeDays == 2)
        #expect(summary.totals.statistics.committedCharacterCount == 60)
        #expect(summary.intervals.reduce(0) { $0 + $1.totals.attempts } == 2)
    }

    @Test("All history includes the earliest practice even when it predates the last year")
    func includeEntireHistory() {
        let old = entry(
            on: now.addingTimeInterval(-500 * 86400), strict: true, count: 32, correct: 30,
            seconds: 10)

        let summary = HistorySummary(entries: [old], period: .all, now: now)

        #expect(summary.activity.days.count > 500)
        #expect(summary.activity.days.first?.characters == 32)
        #expect(summary.activity.days.last?.characters == 0)
    }
}
