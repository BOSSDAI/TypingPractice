import Foundation
import SQLite3

/// Prepares a SQLite connection for the local practice data.
nonisolated enum PracticeSchema {
    enum SchemaError: Error {
        case missingResource
        case sqlite(code: Int32, message: String)
    }

    /// Registers the character check on each connection and creates missing tables on first use.
    ///
    /// - Parameter database: An open connection owned by the caller.
    /// - Throws: An error if the bundled schema cannot be read or SQLite rejects setup.
    static func prepare(on database: OpaquePointer) throws {
        let registration = sqlite3_create_function_v2(
            database, "is_single_character", 1,
            SQLITE_UTF8 | SQLITE_DETERMINISTIC | SQLITE_INNOCUOUS, nil,
            isSingleCharacter, nil, nil, nil)
        guard registration == SQLITE_OK else {
            throw SchemaError.sqlite(
                code: registration, message: String(cString: sqlite3_errmsg(database)))
        }

        for resource in ["mistake-book", "practice-history", "personal-articles"] {
            guard let url = Bundle.main.url(forResource: resource, withExtension: "sql") else {
                throw SchemaError.missingResource
            }
            let sql = try String(contentsOf: url, encoding: .utf8)
            let result = sqlite3_exec(database, sql, nil, nil, nil)
            guard result == SQLITE_OK else {
                throw SchemaError.sqlite(
                    code: result, message: String(cString: sqlite3_errmsg(database)))
            }
        }
    }
}

// SQLite length() counts Unicode scalars. Scoring uses Swift Character boundaries.
private nonisolated func isSingleCharacter(
    _ context: OpaquePointer?, _: Int32,
    _ arguments: UnsafeMutablePointer<OpaquePointer?>?
) {
    guard let value = arguments?[0], let text = sqlite3_value_text(value) else {
        sqlite3_result_null(context)
        return
    }
    let bytes = UnsafeBufferPointer(start: text, count: Int(sqlite3_value_bytes(value)))
    let term = String(decoding: bytes, as: UTF8.self)
    sqlite3_result_int(context, !term.isEmpty && term.dropFirst().isEmpty ? 1 : 0)
}
