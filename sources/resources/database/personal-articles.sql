-- The integer key lets articles share a title and keeps selection stable across edits.
CREATE TABLE IF NOT EXISTS personal_article (
    id      INTEGER PRIMARY KEY,
    title   TEXT NOT NULL CHECK (title <> ''),
    content TEXT NOT NULL CHECK (content <> '')
) STRICT;
