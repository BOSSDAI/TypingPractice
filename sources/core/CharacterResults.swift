/// Mutually exclusive outcomes for a confirmed character within the passage.
enum CharacterResult: CaseIterable {
    case correct, editedBeforeCommit, corrected, incorrect
}

/// A read-only view of one edit. The arrays and sets share storage with the session.
struct CharacterResults {
    private let matches: [Bool]
    private let everIncorrect: Set<Int>
    private let editedBeforeCommit: Set<Int>

    init(_ session: PracticeSession) {
        matches = session.currentCorrectnessByPosition
        everIncorrect = session.positionsEverIncorrect
        editedBeforeCommit = session.positionsEditedBeforeCommit
    }

    var indices: Range<Int> { matches.indices }

    /// A deleted position becomes visible again only when it is retyped.
    var hasMistakes: Bool {
        everIncorrect.contains(where: indices.contains)
            || editedBeforeCommit.contains(where: indices.contains)
    }

    /// A final error takes precedence over both kinds of correction.
    subscript(position: Int) -> CharacterResult {
        guard matches[position] else { return .incorrect }
        if everIncorrect.contains(position) { return .corrected }
        return editedBeforeCommit.contains(position) ? .editedBeforeCommit : .correct
    }

    /// The book counts a term as correct only if every character was right on the first try.
    func containsMistake(in range: Range<Int>) -> Bool {
        range.contains { self[$0] != .correct }
    }

    /// Counts only positions in the passage. Extra input still affects the overall accuracy.
    var counts: [CharacterResult: Int] {
        var counts: [CharacterResult: Int] = [:]
        forEachRun { result, length in
            counts[result, default: 0] += length
        }
        return counts
    }

    /// Visits adjacent equal results together without allocating an array of outcomes.
    func forEachRun(_ visit: (CharacterResult, Int) -> Void) {
        guard !matches.isEmpty else { return }
        var current = self[0]
        var start = 0
        for position in indices.dropFirst() {
            let next = self[position]
            if next != current {
                visit(current, position - start)
                current = next
                start = position
            }
        }
        visit(current, matches.count - start)
    }
}
