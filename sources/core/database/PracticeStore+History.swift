import Foundation
import SQLite3

extension PracticeStore {
    private static let attemptColumns = """
        completed_at_ms, source, title, passage_length, is_shuffled, is_backspace_disabled,
        duration_ms, committed_character_count, correct_character_count, corrected_character_count,
        edited_before_commit_count, keystroke_count, effective_keystroke_count, backspace_count
        """

    /// Writes the completed exercise inside the same transaction as its term scores.
    func insert(_ attempt: PracticeAttempt, completedAt date: Date) throws {
        let sql = """
            INSERT INTO practice_attempt (\(Self.attemptColumns))
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
        try withStatement(sql) { statement in
            try bind(date, to: statement, at: 1)
            try check(sqlite3_bind_text(statement, 2, attempt.source.rawValue, -1, Self.transient))
            if let title = attempt.title {
                try check(sqlite3_bind_text(statement, 3, title, -1, Self.transient))
            }
            let stats = attempt.statistics
            let values = [
                attempt.passageLength, attempt.isShuffled ? 1 : 0,
                attempt.isBackspaceDisabled ? 1 : 0,
                Int((stats.elapsedTime / .milliseconds(1)).rounded()),
                stats.committedCharacterCount, stats.correctCharacterCount, attempt.correctedCount,
                attempt.editedBeforeCommitCount, stats.totalKeystrokeCount,
                stats.effectiveKeystrokeCount, stats.backspaceCount,
            ]
            for (offset, value) in values.enumerated() {
                try check(sqlite3_bind_int64(statement, Int32(offset + 4), Int64(value)))
            }
            try step(statement)
        }
    }

    /// Reads completed exercises newest first, including the first instant of the requested day.
    func history(since start: Date? = nil, now: Date = .now) throws -> [HistoryEntry] {
        try archiveExpiredAttempts(now: now)
        let filter = start == nil ? "" : "WHERE completed_at_ms >= ?"
        let sql = """
            SELECT id, \(Self.attemptColumns) FROM practice_attempt
            \(filter) ORDER BY completed_at_ms DESC, id DESC
            """
        var result: [HistoryEntry] = []
        try withStatement(sql) { statement in
            if let start { try bind(start, to: statement, at: 1) }
            func number(_ index: Int32) -> Int { Int(sqlite3_column_int64(statement, index)) }
            while try step(statement) {
                let source = String(cString: sqlite3_column_text(statement, 2))
                let stats = PracticeStatistics(
                    elapsedTime: .milliseconds(number(7)), totalKeystrokeCount: number(12),
                    effectiveKeystrokeCount: number(13), backspaceCount: number(14),
                    committedCharacterCount: number(8), correctCharacterCount: number(9))
                let attempt = PracticeAttempt(
                    source: Passage.Source(rawValue: source) ?? .editor,
                    title: sqlite3_column_text(statement, 3).map { String(cString: $0) },
                    passageLength: number(4), isShuffled: number(5) != 0,
                    isBackspaceDisabled: number(6) != 0, statistics: stats,
                    correctedCount: number(10), editedBeforeCommitCount: number(11))
                result.append(
                    HistoryEntry(
                        id: sqlite3_column_int64(statement, 0),
                        completedAt: Date(timeIntervalSince1970: Double(number(1)) / 1000),
                        attempt: attempt))
            }
        }
        return result
    }
}
