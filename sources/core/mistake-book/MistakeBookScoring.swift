import Foundation

/// Aggregated per term, without retaining what the user typed or how a mistake was made.
struct TermScore: Equatable {
    var correct = 0
    var errors = 0
}

/// Offsets live only until the next attempt, so confirming a review cannot rescore a term.
struct MistakeBookScore {
    private(set) var totals: [String: TermScore] = [:]
    private(set) var occurrences: Set<Range<Int>> = []

    mutating func record(_ text: String, at range: Range<Int>, isError: Bool) {
        guard occurrences.insert(range).inserted else { return }
        if isError {
            totals[text, default: TermScore()].errors += 1
        } else {
            totals[text, default: TermScore()].correct += 1
        }
    }
}

/// The automatic matches and their previous values are needed only until review or restart.
struct RecordedBookScore {
    let completedAt: Date
    let score: MistakeBookScore
    let previous: [String: MistakeBookEntry]
}

/// A prefix tree built when book membership changes, never on individual keystrokes.
struct MistakeBookIndex {
    private struct Node {
        var children: [Character: Int] = [:]
        var term: String?
    }

    private var nodes = [Node()]

    init(terms: [String]) {
        for term in terms {
            var current = 0
            for character in term {
                if let next = nodes[current].children[character] {
                    current = next
                } else {
                    let next = nodes.count
                    nodes[current].children[character] = next
                    nodes.append(Node())
                    current = next
                }
            }
            nodes[current].term = term
        }
    }

    /// Scores active terms once per occurrence. A corrected or edited character still counts as an error.
    func score(_ session: PracticeSession) -> MistakeBookScore {
        var result = MistakeBookScore()
        guard session.isCompleted, nodes.count > 1 else { return result }
        let characters = Array(session.passage.text)
        let outcomes = session.characterResults
        if let ranges = session.passage.drillRanges {
            // Never join adjacent drill terms or count a shorter word inside an assigned phrase.
            for range in ranges {
                if let match = longestMatch(in: characters[range]), match.range == range {
                    result.record(
                        match.term, at: range, isError: outcomes.containsMistake(in: range))
                }
            }
        } else {
            var index = 0
            while index < characters.count {
                guard let match = longestMatch(in: characters[index...]) else {
                    index += 1
                    continue
                }
                result.record(
                    match.term, at: match.range, isError: outcomes.containsMistake(in: match.range))
                index = match.range.upperBound
            }
        }
        return result
    }

    /// Prefer the longest word starting here, falling back to a shorter complete prefix.
    private func longestMatch(in text: ArraySlice<Character>) -> (term: String, range: Range<Int>)?
    {
        var current = 0
        var match: (String, Range<Int>)?
        for index in text.indices {
            guard let next = nodes[current].children[text[index]] else { break }
            current = next
            if let term = nodes[current].term {
                match = (term, text.startIndex..<(index + 1))
            }
        }
        return match
    }
}
