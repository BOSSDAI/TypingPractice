import Foundation

/// A selection belongs to a passage occurrence. Equal words can be edited independently.
struct ReviewSelection: Equatable, Identifiable {
    let range: Range<Int>
    let modes: Set<PassageHighlight>
    var isIncluded = true
    var id: Int { range.lowerBound }
}

/// Edits suggestions in passage coordinates without changing the completed attempt.
struct MistakeReviewDraft {
    enum Edge { case left, right }

    static let modes: [PassageHighlight] = [.editedBeforeCommit, .corrected, .incorrect]
    var enabledModes = Set(modes)

    let characters: [Character]
    let highlights: [Int: PassageHighlight]
    let original: [ReviewSelection]
    let omissions: [Range<Int>]
    private(set) var selections: [ReviewSelection]
    private var undoStack: [[ReviewSelection]] = []
    private(set) var expanded: Set<Int> = []

    /// A drill has known word boundaries. For ordinary passages use the last surviving IME commits.
    init(session: PracticeSession) {
        let ranges = session.passage.drillRanges ?? session.mistakeTerms.map(\.range)
        self.init(session: session, suggestions: ranges, requireMistake: true)
    }

    /// Accepts explicit, ordered, non-overlapping suggestions independently of how they were made.
    init(session: PracticeSession, suggestions: [Range<Int>], requireMistake: Bool = false) {
        let text = Array(session.passage.text)
        characters = text
        var marks: [Int: PassageHighlight] = [:]
        for (position, matches) in session.currentCorrectnessByPosition.enumerated()
        where text[position].isPracticeIdeograph {
            if !matches {
                marks[position] = .incorrect
            } else if session.positionsEverIncorrect.contains(position) {
                marks[position] = .corrected
            } else if session.positionsEditedBeforeCommit.contains(position) {
                marks[position] = .editedBeforeCommit
            }
        }
        highlights = marks

        // Even a mixed suggestion must never include a number, punctuation or a line break.
        original = suggestions.flatMap { range -> [ReviewSelection] in
            text[range.clamped(to: text.indices)].split { !$0.isPracticeIdeograph }.compactMap {
                let span = $0.startIndex..<$0.endIndex
                let modes = Set(span.compactMap { marks[$0] })
                // A mixed IME commit may contain an error only in the Latin or numeric part.
                guard !requireMistake || !modes.isEmpty else { return nil }
                return ReviewSelection(range: span, modes: modes)
            }
        }
        selections = original
        omissions = Self.findOmissions(between: original, count: text.count)
    }

    /// Keep edited ranges visible, even when a filter temporarily hides their outlines.
    func canCollapse(_ gap: Range<Int>) -> Bool {
        !selections.contains { $0.range.overlaps(gap) }
    }

    /// Toggles just this section of context without changing the selection history.
    mutating func toggleOmission(_ gap: Range<Int>) {
        if expanded.contains(gap.lowerBound) {
            if canCollapse(gap) { expanded.remove(gap.lowerBound) }
        } else {
            expanded.insert(gap.lowerBound)
        }
    }

    /// Filters never overwrite a manual exclusion or a resized range.
    var visibleSelections: [ReviewSelection] {
        selections.filter(isVisible)
    }

    var includedRanges: [Range<Int>] {
        visibleSelections.filter(\.isIncluded).map(\.range)
    }

    var includedTerms: [String] {
        includedRanges.map { String(characters[$0]) }
    }

    /// Confirmed ranges replace overlapping automatic matches. Repeated occurrences elsewhere
    /// in the passage keep their original scores, even when they spell the same term.
    func revisedTotals(replacing automatic: MistakeBookScore) -> [String: TermScore] {
        let accepted = includedRanges
        let positions = Set(accepted.joined())
        var revised: [String: TermScore] = [:]
        for range in automatic.occurrences where !positions.isDisjoint(with: range) {
            let term = String(characters[range])
            var score = revised[term] ?? automatic.totals[term] ?? TermScore()
            if range.contains(where: { highlights[$0] != nil }) {
                score.errors -= 1
            } else {
                score.correct -= 1
            }
            revised[term] = score
        }
        for range in accepted {
            let term = String(characters[range])
            revised[term, default: automatic.totals[term] ?? TermScore()].errors += 1
        }
        return revised
    }

    /// A merged term remains visible while any of its mistake types is enabled.
    func isVisible(_ term: ReviewSelection) -> Bool {
        !term.modes.isDisjoint(with: enabledModes)
            || (term.modes.isEmpty && !enabledModes.isEmpty)
    }

    /// Borders can shrink past the original mistake. Keep its type on an unmarked fragment.
    private func selection(in range: Range<Int>, inheriting source: ReviewSelection)
        -> ReviewSelection
    {
        let modes = Set(range.compactMap { highlights[$0] })
        return ReviewSelection(range: range, modes: modes.isEmpty ? source.modes : modes)
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canReset: Bool { selections != original || !expanded.isEmpty }

    /// Includes or excludes an occurrence without losing its adjusted bounds.
    mutating func toggle(_ id: Int) {
        guard let index = selections.firstIndex(where: { $0.id == id }) else { return }
        undoStack.append(selections)
        selections[index].isIncluded.toggle()
    }

    /// Splits at a character boundary, leaving the two terms independently selectable.
    mutating func split(_ id: Int, at boundary: Int) {
        guard let index = selections.firstIndex(where: { $0.id == id }) else { return }
        let range = selections[index].range
        guard selections[index].isIncluded, boundary > range.lowerBound, range.contains(boundary)
        else { return }
        undoStack.append(selections)
        let source = selections[index]
        let left = selection(in: range.lowerBound..<boundary, inheriting: source)
        let right = selection(in: boundary..<range.upperBound, inheriting: source)
        selections.replaceSubrange(index...index, with: [left, right])
    }

    private func canInclude(_ index: Int) -> Bool {
        guard characters.indices.contains(index), characters[index].isPracticeIdeograph else {
            return false
        }
        return !selections.contains { $0.range.contains(index) && !isVisible($0) }
    }

    /// Limits an extension to the same run of Han characters.
    func canExtend(_ selection: ReviewSelection, toward edge: Edge) -> Bool {
        let index = edge == .left ? selection.id - 1 : selection.range.upperBound
        return canInclude(index)
    }

    /// Computes a drag preview from the original selection on every move, including any merge.
    func resizing(_ id: Int, edge: Edge, to position: Int) -> [ReviewSelection] {
        guard let selection = selections.first(where: { $0.id == id && $0.isIncluded }) else {
            return selections
        }
        var lower = selection.range.lowerBound
        var upper = selection.range.upperBound
        switch edge {
        case .left:
            while lower > max(0, position), canInclude(lower - 1) { lower -= 1 }
            lower = max(lower, min(position, upper - 1))
        case .right:
            while upper < min(position, characters.count), canInclude(upper) {
                upper += 1
            }
            upper = min(upper, max(position, lower + 1))
        }

        var range = lower..<upper
        var result: [ReviewSelection] = []
        for other in selections where other.id != id {
            if range.overlaps(other.range) {
                range =
                    min(
                        range.lowerBound, other.range.lowerBound)..<max(
                        range.upperBound, other.range.upperBound)
            } else {
                result.append(other)
            }
        }
        result.append(self.selection(in: range, inheriting: selection))
        return result.sorted { $0.id < $1.id }
    }

    /// Saves a whole drag as one undoable edit.
    mutating func apply(_ edited: [ReviewSelection]) {
        guard edited != selections else { return }
        undoStack.append(selections)
        selections = edited
        revealSelections()
    }

    /// Restores the original selection and compact passage.
    mutating func reset() {
        apply(original)
        expanded.removeAll()
    }

    /// Reverts the most recent selection change without hiding a restored selection.
    mutating func undo() {
        guard let previous = undoStack.popLast() else { return }
        selections = previous
        revealSelections()
    }

    private mutating func revealSelections() {
        for gap in omissions where !canCollapse(gap) {
            expanded.insert(gap.lowerBound)
        }
    }

    /// Leave five characters on each side and avoid replacing short gaps with an ellipsis.
    private static func findOmissions(between terms: [ReviewSelection], count: Int) -> [Range<Int>]
    {
        var gaps: [Range<Int>] = []
        var start = 0
        for term in terms {
            let end = term.range.lowerBound - 5
            if end - start >= 4 { gaps.append(start..<end) }
            start = term.range.upperBound + 5
        }
        if count - start >= 4 { gaps.append(start..<count) }
        return gaps
    }
}
