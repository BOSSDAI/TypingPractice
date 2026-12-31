-- One row per completed attempt. Never store the passage, input, or key events.
-- Use additive counts so totals and rates can be calculated for any date range.
CREATE TABLE IF NOT EXISTS practice_attempt (
    id                          INTEGER PRIMARY KEY,
    completed_at_ms             INTEGER NOT NULL,
    duration_ms                 INTEGER NOT NULL CHECK (duration_ms >= 0),
    source                      TEXT NOT NULL,
    title                       TEXT CHECK (title IS NULL OR source = 'online'),
    passage_length              INTEGER NOT NULL CHECK (passage_length > 0),
    is_shuffled                 INTEGER NOT NULL CHECK (is_shuffled IN (0, 1)),
    is_backspace_disabled       INTEGER NOT NULL CHECK (is_backspace_disabled IN (0, 1)),

    committed_character_count   INTEGER NOT NULL CHECK (committed_character_count >= passage_length),
    correct_character_count     INTEGER NOT NULL CHECK (correct_character_count BETWEEN 0 AND passage_length),
    corrected_character_count   INTEGER NOT NULL CHECK (corrected_character_count >= 0),
    edited_before_commit_count  INTEGER NOT NULL CHECK (edited_before_commit_count >= 0),
    keystroke_count             INTEGER NOT NULL CHECK (keystroke_count >= 0),
    effective_keystroke_count   INTEGER NOT NULL CHECK (effective_keystroke_count BETWEEN 0 AND keystroke_count),
    backspace_count             INTEGER NOT NULL CHECK (backspace_count BETWEEN 0 AND keystroke_count),

    -- Corrections before and after committing are disjoint subsets of correct answers.
    CHECK (corrected_character_count + edited_before_commit_count <= correct_character_count)
) STRICT;

CREATE INDEX IF NOT EXISTS practice_attempt_by_time ON practice_attempt(completed_at_ms DESC, id DESC);
