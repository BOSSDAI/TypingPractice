import Foundation
import SQLite3

/// Owns one SQLite connection for the lifetime of the practice window.
final class PracticeStore {
    private let database: OpaquePointer
    static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private static let columns = """
        term_text, added_at_ms, correct_count, error_count, last_practiced_at_ms,
        last_correct_at_ms, last_error_at_ms
        """

    /// Opens the app's sandboxed book, creating the application support directory if needed.
    static func openLocal() throws -> PracticeStore {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: true
        ).appendingPathComponent("TypingPractice", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try PracticeStore(
            path: directory.appendingPathComponent("mistake-book.sqlite").path)
    }

    /// Opens a file or a private SQLite memory database and registers the bundled schema.
    init(path: String) throws {
        var connection: OpaquePointer?
        let status = sqlite3_open(path, &connection)
        guard status == SQLITE_OK, let connection else {
            let message = String(cString: sqlite3_errmsg(connection))
            sqlite3_close(connection)
            throw PracticeSchema.SchemaError.sqlite(code: status, message: message)
        }
        database = connection
        try PracticeSchema.prepare(on: connection)
        try archiveExpiredAttempts()
    }

    deinit {
        sqlite3_close(database)
    }

    /// Loads only active entries. Removed terms retain their scores in SQLite.
    func entries() throws -> [MistakeBookEntry] {
        var entries: [MistakeBookEntry] = []
        let sql = """
            SELECT \(Self.columns) FROM practice_term
            WHERE added_at_ms IS NOT NULL ORDER BY added_at_ms DESC, id
            """
        try withStatement(sql) { statement in
            while try step(statement) {
                entries.append(entry(from: statement))
            }
        }
        return entries
    }

    /// Commits a batch of additions or removals together. Undo supplies the original dates.
    func updateMembership(adding entries: [MistakeBookEntry], removing terms: Set<String>) throws
        -> [MistakeBookEntry]
    {
        try transaction {
            try add(entries.map { ($0.text, $0.added) })
            if !terms.isEmpty {
                let sql = "UPDATE practice_term SET added_at_ms = NULL WHERE term_text = ?"
                try withStatement(sql) { statement in
                    for term in terms {
                        try bind(term, to: statement)
                        try step(statement)
                    }
                }
            }
            return try self.entries()
        }
    }

    /// Save one history row and its automatic scores together, even when no terms matched.
    func recordCompletedAttempt(
        _ attempt: PracticeAttempt, at date: Date, scores: [String: TermScore]
    ) throws -> [MistakeBookEntry] {
        try transaction {
            try insert(attempt, completedAt: date)
            return try updateScores(scores, at: date, replacing: nil)
        }
    }

    /// Add accepted terms at review time and revise only their scores for the original attempt.
    func applyMistakeReview(
        _ totals: [String: TermScore], adding terms: [String], at addedAt: Date,
        replacing recorded: RecordedBookScore
    ) throws -> [MistakeBookEntry] {
        try transaction {
            try add(terms.map { ($0, addedAt) })
            return try updateScores(totals, at: recorded.completedAt, replacing: recorded)
        }
    }

    /// Apply the difference from any automatic matches and return only affected active rows.
    private func updateScores(
        _ totals: [String: TermScore], at date: Date, replacing recorded: RecordedBookScore?
    ) throws -> [MistakeBookEntry] {
        guard !totals.isEmpty else { return [] }
        let sql = """
            UPDATE practice_term SET
                correct_count = correct_count + ?2, error_count = error_count + ?3,
                last_correct_at_ms = CASE
                    WHEN ?2 > 0 THEN ?4
                    WHEN ?2 < 0 AND last_correct_at_ms = ?4 THEN ?5
                    ELSE last_correct_at_ms END,
                last_error_at_ms = CASE
                    WHEN ?3 > 0 THEN ?4
                    WHEN ?3 < 0 AND last_error_at_ms = ?4 THEN ?6
                    ELSE last_error_at_ms END
            WHERE term_text = ?1 AND (added_at_ms IS NOT NULL OR ?2 < 0 OR ?3 < 0)
            RETURNING \(Self.columns)
            """
        var updated: [MistakeBookEntry] = []
        try withStatement(sql) { statement in
            for (term, score) in totals {
                try bind(term, to: statement)
                let automatic = recorded?.score.totals[term] ?? TermScore()
                let previous = recorded?.previous[term]
                try check(
                    sqlite3_bind_int64(statement, 2, Int64(score.correct - automatic.correct)))
                try check(
                    sqlite3_bind_int64(statement, 3, Int64(score.errors - automatic.errors)))
                try bind(date, to: statement, at: 4)
                try bind(score.correct > 0 ? date : previous?.lastCorrect, to: statement, at: 5)
                try bind(score.errors > 0 ? date : previous?.lastError, to: statement, at: 6)
                while try step(statement) {
                    // The user can remove a term between finishing and opening review.
                    if sqlite3_column_type(statement, 1) != SQLITE_NULL {
                        updated.append(entry(from: statement))
                    }
                }
            }
        }
        return updated
    }

    private func add(_ terms: [(String, Date)]) throws {
        guard !terms.isEmpty else { return }
        let sql = """
            INSERT INTO practice_term(term_text, added_at_ms) VALUES (?, ?)
            ON CONFLICT(term_text) DO UPDATE SET added_at_ms = excluded.added_at_ms
            WHERE practice_term.added_at_ms IS NULL
            """
        try withStatement(sql) { statement in
            for (term, date) in terms {
                try bind(term, to: statement)
                try check(sqlite3_bind_int64(statement, 2, milliseconds(date)))
                try step(statement)
            }
        }
    }

    private func entry(from statement: OpaquePointer) -> MistakeBookEntry {
        func optionalDate(_ column: Int32) -> Date? {
            guard sqlite3_column_type(statement, column) != SQLITE_NULL else { return nil }
            return Date(
                timeIntervalSince1970: Double(sqlite3_column_int64(statement, column)) / 1000)
        }
        return MistakeBookEntry(
            text: String(cString: sqlite3_column_text(statement, 0)),
            added: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 1)) / 1000),
            correct: Int(sqlite3_column_int64(statement, 2)),
            errors: Int(sqlite3_column_int64(statement, 3)),
            lastPractice: optionalDate(4), lastCorrect: optionalDate(5), lastError: optionalDate(6))
    }

    func bind(_ date: Date?, to statement: OpaquePointer, at index: Int32) throws {
        if let date {
            try check(sqlite3_bind_int64(statement, index, milliseconds(date)))
        } else {
            try check(sqlite3_bind_null(statement, index))
        }
    }

    private func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    func transaction<T>(_ changes: () throws -> T) throws -> T {
        try check(sqlite3_exec(database, "BEGIN IMMEDIATE", nil, nil, nil))
        do {
            let result = try changes()
            try check(sqlite3_exec(database, "COMMIT", nil, nil, nil))
            return result
        } catch {
            sqlite3_exec(database, "ROLLBACK", nil, nil, nil)
            throw error
        }
    }

    func withStatement(_ sql: String, perform: (OpaquePointer) throws -> Void) throws {
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(database, sql, -1, &statement, nil))
        guard let statement else { return }
        defer { sqlite3_finalize(statement) }
        try perform(statement)
    }

    private func bind(_ term: String, to statement: OpaquePointer) throws {
        try check(sqlite3_reset(statement))
        let normalized = term.precomposedStringWithCanonicalMapping
        try check(sqlite3_bind_text(statement, 1, normalized, -1, Self.transient))
    }

    @discardableResult
    func step(_ statement: OpaquePointer) throws -> Bool {
        let status = sqlite3_step(statement)
        if status == SQLITE_ROW { return true }
        if status != SQLITE_DONE { try check(status) }
        return false
    }

    func check(_ status: Int32) throws {
        guard status != SQLITE_OK else { return }
        throw PracticeSchema.SchemaError.sqlite(
            code: status, message: String(cString: sqlite3_errmsg(database)))
    }
}
