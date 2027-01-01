import Foundation
import SQLite3
import Testing

@testable import TypingPractice

@MainActor
struct HistoryRetentionTests {
    private let calendar = Calendar.current
    private let now = Date.now

    private func attempt(disabled: Bool = false) -> PracticeAttempt {
        PracticeAttempt(
            source: .online, title: "旧文章", passageLength: 10, isShuffled: false,
            isBackspaceDisabled: disabled,
            statistics: PracticeStatistics(
                elapsedTime: .seconds(30), totalKeystrokeCount: 20, effectiveKeystrokeCount: 18,
                backspaceCount: disabled ? 0 : 1, committedCharacterCount: 10,
                correctCharacterCount: 9),
            correctedCount: disabled ? 0 : 2, editedBeforeCommitCount: disabled ? 0 : 1)
    }

    @Test("The 90th day remains visible at midnight, while older rows become daily counts")
    func archiveAtMidnight() throws {
        let store = try PracticeStore(path: ":memory:")
        let workspace = PracticeWorkspace { store }
        let cutoff = try #require(
            calendar.date(byAdding: .day, value: -89, to: calendar.startOfDay(for: now)))
        let expired = cutoff.addingTimeInterval(-0.001)
        try store.insert(attempt(), completedAt: expired)
        try store.insert(attempt(), completedAt: expired.addingTimeInterval(-60))
        try store.insert(attempt(disabled: true), completedAt: expired)
        try store.insert(attempt(), completedAt: cutoff)

        let summary = try workspace.history(period: .all, now: now)
        let week = try workspace.history(period: .week, now: now)

        #expect(summary.entries.map(\.completedAt) == [cutoff])
        #expect(try store.archivedDays().count == 2)
        #expect(summary.activeDays == 2)
        #expect(summary.totals.attempts == 4)
        #expect(summary.totals.statistics.correctCharactersPerMinute == 18)
        #expect(summary.totals.statistics.calculateAccuracy() == 0.9)
        #expect(summary.totals.statistics.backspaceCount == 3)
        #expect(summary.totals.statistics.effectiveKeystrokeCount == 72)
        #expect(summary.totals.firstTryAccuracy == 0.675)
        #expect(
            summary.activity.days.first { $0.date == calendar.startOfDay(for: expired) }?.characters
                == 30)
        #expect(summary.intervals.reduce(0) { $0 + $1.totals.attempts } == 4)
        #expect(week.totals.attempts == 0)
        #expect(week.activeDays == 0)
        #expect(week.activity.days.count == 7)
    }

    @Test("Archive queries include both editing rules from the first local day")
    func archiveRange() throws {
        let store = try PracticeStore(path: ":memory:")
        let first = try #require(HistoryPeriod.year.start(through: now, calendar: calendar))
        try store.insert(attempt(), completedAt: first.addingTimeInterval(-1))
        try store.insert(attempt(), completedAt: first)
        try store.insert(attempt(disabled: true), completedAt: first.addingTimeInterval(60))
        try store.insert(attempt(), completedAt: now)
        let workspace = PracticeWorkspace { store }

        let year = try workspace.history(period: .year, now: now)
        let archive = try store.archivedDays(since: first)
        let recent = try store.archivedDays(since: HistoryPeriod.month.start(through: now))
        let all = try workspace.history(period: .all, now: now)

        #expect(archive.map(\.start) == [first, first])
        #expect(Set(archive.map(\.isBackspaceDisabled)) == [true, false])
        #expect(recent.isEmpty)
        #expect(year.totals.attempts == 3)
        #expect(year.activeDays == 2)
        #expect(all.totals.attempts == 4)
        #expect(all.activeDays == 3)
    }

    @Test("Opening a database archives stale details, including late rows for an archived day")
    func archiveOnOpen() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let old = try #require(calendar.date(byAdding: .day, value: -100, to: now))
        do {
            let store = try PracticeStore(path: url.path)
            try store.insert(attempt(), completedAt: old)
        }

        let store = try PracticeStore(path: url.path)
        #expect(try store.archivedDays().first?.attempts == 1)
        try store.insert(attempt(), completedAt: old)
        try store.archiveExpiredAttempts()
        try store.archiveExpiredAttempts()

        let rows = try store.history()
        #expect(rows.isEmpty)
        #expect(try store.archivedDays().first?.attempts == 2)
    }

    @Test("An interrupted delete leaves details intact and counters unchanged until retry")
    func rollback() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = try PracticeStore(path: url.path)
        let old = try #require(calendar.date(byAdding: .day, value: -120, to: now))
        try store.insert(attempt(), completedAt: old)
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let trigger = """
            CREATE TRIGGER reject_delete BEFORE DELETE ON practice_attempt
            BEGIN SELECT RAISE(ABORT, 'blocked'); END;
            """
        try #require(sqlite3_exec(db, trigger, nil, nil, nil) == SQLITE_OK)

        #expect(throws: PracticeSchema.SchemaError.self) { try store.archiveExpiredAttempts() }

        #expect(try store.archivedDays().count == 0)
        #expect(try store.history(now: old).count == 1)
        try #require(sqlite3_exec(db, "DROP TRIGGER reject_delete", nil, nil, nil) == SQLITE_OK)
        try store.archiveExpiredAttempts()
        #expect(try store.archivedDays().first?.attempts == 1)
        #expect(try store.history().count == 0)
    }
}
