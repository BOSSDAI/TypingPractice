-- Store timestamps as milliseconds since the Unix epoch.
-- During review, count each passage position once, even after multiple corrections.
-- Keep error types, mistyped text, IME input and surrounding text in memory only.
-- Aggregate counts by term and apply all updates for an attempt in one transaction.

CREATE TABLE IF NOT EXISTS practice_term (
    id                    INTEGER PRIMARY KEY,
    -- Normalize terms to NFC before writing.
    term_text             TEXT NOT NULL UNIQUE CHECK (term_text <> ''),
    -- Register is_single_character on each connection to match Swift's Character boundaries.
    kind                  TEXT GENERATED ALWAYS AS (
        CASE WHEN is_single_character(term_text) THEN 'character' ELSE 'phrase' END
    ) VIRTUAL,
    -- Clear this timestamp to remove a term from the book while keeping its scores.
    added_at_ms           INTEGER,

    correct_count         INTEGER NOT NULL DEFAULT 0 CHECK (correct_count >= 0),
    error_count           INTEGER NOT NULL DEFAULT 0 CHECK (error_count >= 0),
    practice_count        INTEGER GENERATED ALWAYS AS (
        correct_count + error_count
    ) VIRTUAL,
    -- Accuracy ranges from 0 to 1 and is NULL until the first attempt.
    accuracy              REAL GENERATED ALWAYS AS (
        1.0 * correct_count / NULLIF(practice_count, 0)
    ) VIRTUAL,

    last_correct_at_ms    INTEGER,
    last_error_at_ms      INTEGER,
    -- If either timestamp is NULL, SQLite's two-argument MAX returns NULL.
    -- Fall back to the available timestamp.
    last_practiced_at_ms  INTEGER GENERATED ALWAYS AS (
        COALESCE(MAX(last_correct_at_ms, last_error_at_ms), last_correct_at_ms, last_error_at_ms)
    ) VIRTUAL
) STRICT;
