import Foundation
import SQLite3

extension PracticeStore {
    /// Keep today and the previous 89 days. Use calendar boundaries even on 23- or 25-hour days.
    func archiveExpiredAttempts(now: Date = .now) throws {
        let calendar = Calendar.current
        guard
            let cutoff = calendar.date(
                byAdding: .day, value: -89, to: calendar.startOfDay(for: now))
        else { return }

        // A normal read should not need a write lock.
        let expired = "FROM practice_attempt WHERE completed_at_ms < ?"
        var needsArchive = false
        try withStatement("SELECT 1 \(expired) LIMIT 1") { statement in
            try bind(cutoff, to: statement, at: 1)
            needsArchive = try step(statement)
        }
        guard needsArchive else { return }

        // Reuse exactly the same cutoff for both statements. A failed delete also rolls back
        // the counters, so retrying cannot double-count any expired attempts.
        let aggregate = """
            INSERT INTO practice_day (
                practice_date, is_backspace_disabled, attempt_count, duration_ms,
                committed_character_count, correct_character_count, corrected_character_count,
                edited_before_commit_count, keystroke_count, effective_keystroke_count, backspace_count
            )
            SELECT date(completed_at_ms / 1000.0, 'unixepoch', 'localtime'),
                is_backspace_disabled, count(*), sum(duration_ms), sum(committed_character_count),
                sum(correct_character_count), sum(corrected_character_count),
                sum(edited_before_commit_count), sum(keystroke_count),
                sum(effective_keystroke_count), sum(backspace_count)
            \(expired)
            GROUP BY 1, 2
            ON CONFLICT (practice_date, is_backspace_disabled) DO UPDATE SET
                attempt_count = attempt_count + excluded.attempt_count,
                duration_ms = duration_ms + excluded.duration_ms,
                committed_character_count = committed_character_count + excluded.committed_character_count,
                correct_character_count = correct_character_count + excluded.correct_character_count,
                corrected_character_count = corrected_character_count + excluded.corrected_character_count,
                edited_before_commit_count = edited_before_commit_count + excluded.edited_before_commit_count,
                keystroke_count = keystroke_count + excluded.keystroke_count,
                effective_keystroke_count = effective_keystroke_count + excluded.effective_keystroke_count,
                backspace_count = backspace_count + excluded.backspace_count
            """
        try transaction {
            for sql in [aggregate, "DELETE \(expired)"] {
                try withStatement(sql) { statement in
                    try bind(cutoff, to: statement, at: 1)
                    try step(statement)
                }
            }
        }
    }

    /// Reads daily counters starting with the given local day, or the entire archive.
    func archivedDays(since start: Date? = nil) throws -> [PracticeDay] {
        // ISO calendar dates sort chronologically in the existing primary key.
        let filter = start == nil ? "" : "WHERE practice_date >= ?"
        let sql = """
            SELECT practice_date, is_backspace_disabled, attempt_count, duration_ms,
                committed_character_count, correct_character_count, corrected_character_count,
                edited_before_commit_count, keystroke_count, effective_keystroke_count, backspace_count
            FROM practice_day
            \(filter)
            """
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.dateFormat = "yyyy-MM-dd"
        var days: [PracticeDay] = []
        try withStatement(sql) { statement in
            if let start {
                let day = format.string(from: start)
                try check(sqlite3_bind_text(statement, 1, day, -1, Self.transient))
            }
            func number(_ index: Int32) -> Int { Int(sqlite3_column_int64(statement, index)) }
            while try step(statement) {
                let date = String(cString: sqlite3_column_text(statement, 0))
                guard let start = format.date(from: date) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let stats = PracticeStatistics(
                    elapsedTime: .milliseconds(number(3)), totalKeystrokeCount: number(8),
                    effectiveKeystrokeCount: number(9), backspaceCount: number(10),
                    committedCharacterCount: number(4), correctCharacterCount: number(5))
                days.append(
                    PracticeDay(
                        start: start, isBackspaceDisabled: number(1) != 0,
                        attempts: number(2), statistics: stats, corrections: number(6) + number(7)))
            }
        }
        return days
    }
}
