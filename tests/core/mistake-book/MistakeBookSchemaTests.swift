import SQLite3
import Testing

@testable import TypingPractice

final class MistakeBookSchemaTests {
    private let database: OpaquePointer

    init() throws {
        var connection: OpaquePointer?
        let status = sqlite3_open(":memory:", &connection)
        database = try #require(connection)
        try #require(status == SQLITE_OK)
        try MistakeBookSchema.prepare(on: database)
    }

    deinit {
        sqlite3_close(database)
    }

    @Test("A term with no practice has no accuracy or last practice time")
    func initializeTerm() throws {
        try execute("INSERT INTO practice_term(term_text) VALUES ('晨')")

        try MistakeBookSchema.prepare(on: database)

        try expectRow("practice_count = 0 AND accuracy IS NULL AND last_practiced_at_ms IS NULL")
    }

    @Test(
        "The generated kind uses the same character boundaries as practice scoring",
        arguments: [
            ("晨", "character"), ("葛\u{E0100}", "character"), ("清晨", "phrase"), ("𠮷野", "phrase"),
        ])
    func classifyTerm(term: String, expectedKind: String) throws {
        let sql = "INSERT INTO practice_term(term_text) VALUES ('\(term)')"

        try execute(sql)

        try expectRow("kind = '\(expectedKind)'")
    }

    @Test("Removing a term keeps its scores, including the most recent result of each kind")
    func preserveStatistics() throws {
        try execute(
            """
            INSERT INTO practice_term(term_text, added_at_ms, error_count, last_error_at_ms)
            VALUES ('清晨', 100, 1, 100)
            """)
        try expectRow("last_practiced_at_ms = 100 AND accuracy = 0")

        try execute(
            """
            UPDATE practice_term SET correct_count = 3, last_correct_at_ms = 200, added_at_ms = NULL
            """)

        try expectRow(
            """
            added_at_ms IS NULL AND practice_count = 4 AND accuracy = 0.75
            AND last_practiced_at_ms = 200 AND last_error_at_ms = 100
            """)
    }

    @Test(
        "Invalid terms and negative counts are rejected",
        arguments: [
            "INSERT INTO practice_term(term_text) VALUES ('晨')",
            "INSERT INTO practice_term(term_text) VALUES ('')",
            "UPDATE practice_term SET correct_count = -1",
            "UPDATE practice_term SET error_count = -1",
        ])
    func rejectInvalidWrite(sql: String) throws {
        try execute("INSERT INTO practice_term(term_text) VALUES ('晨')")

        let result = sqlite3_exec(database, sql, nil, nil, nil)

        #expect(result == SQLITE_CONSTRAINT)
    }

    private func execute(_ sql: String) throws {
        let result = sqlite3_exec(database, sql, nil, nil, nil)
        try #require(result == SQLITE_OK, "\(String(cString: sqlite3_errmsg(database)))")
    }

    private func expectRow(_ condition: String, sourceLocation: SourceLocation = #_sourceLocation)
        throws
    {
        var statement: OpaquePointer?
        let sql = "SELECT 1 FROM practice_term WHERE \(condition)"
        let result = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
        defer { sqlite3_finalize(statement) }
        try #require(result == SQLITE_OK, sourceLocation: sourceLocation)
        #expect(
            sqlite3_step(statement) == SQLITE_ROW, "\(condition)", sourceLocation: sourceLocation)
    }
}
