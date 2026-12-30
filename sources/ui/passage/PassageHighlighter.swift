import SwiftUI

/// Mutually exclusive results in the order shown after practice.
enum PassageHighlight: CaseIterable {
    case correct, editedBeforeCommit, corrected, incorrect

    var title: LocalizedStringKey {
        switch self {
        case .correct: "一次正确"
        case .editedBeforeCommit: "上屏前修改"
        case .corrected: "上屏后修改"
        case .incorrect: "错误"
        }
    }
}

/// Assigns one background to each continuous run of the same typing result.
struct PassageHighlighter {
    let correct: Color
    let incorrect: Color
    let corrected: Color
    let editedBeforeCommit: Color

    init(colorScheme: ColorScheme) {
        let opacity = colorScheme == .dark ? 0.36 : 0.26
        correct = .green.opacity(opacity)
        incorrect = .red.opacity(opacity)
        editedBeforeCommit = Color(red: 0, green: 0.72, blue: 1)
            .opacity(colorScheme == .dark ? 0.48 : 0.40)
        corrected = .indigo.opacity(colorScheme == .dark ? 0.43 : 0.26)
    }

    /// Returns the same background for a passage character and its legend swatch.
    func color(for highlight: PassageHighlight) -> Color {
        switch highlight {
        case .correct: correct
        case .editedBeforeCommit: editedBeforeCommit
        case .corrected: corrected
        case .incorrect: incorrect
        }
    }

    /// Highlights confirmed characters, leaving the untyped suffix unstyled.
    ///
    /// - Parameter session: The original text, current matches and positions ever mistyped.
    /// - Returns: The entire passage, indexed by Swift characters just like the score.
    func highlight(_ session: PracticeSession) -> AttributedString {
        var text = AttributedString(session.passage.text)
        var runStart = text.startIndex
        Self.forEachRun(in: session) { highlight, length in
            let runEnd = text.characters.index(runStart, offsetBy: length)
            text[runStart..<runEnd].backgroundColor = color(for: highlight)
            runStart = runEnd
        }
        return text
    }

    /// Counts highlighted passage characters, excluding any extra input beyond the passage.
    static func counts(in session: PracticeSession) -> [PassageHighlight: Int] {
        var counts: [PassageHighlight: Int] = [:]
        forEachRun(in: session) { highlight, length in
            counts[highlight, default: 0] += length
        }
        return counts
    }

    private static func forEachRun(
        in session: PracticeSession, _ visit: (PassageHighlight, Int) -> Void
    ) {
        let matches = session.currentCorrectnessByPosition
        let mistakes = session.positionsEverIncorrect
        let compositionEdits = session.positionsEditedBeforeCommit
        func result(at position: Int) -> PassageHighlight {
            guard matches[position] else { return .incorrect }
            if mistakes.contains(position) { return .corrected }
            return compositionEdits.contains(position) ? .editedBeforeCommit : .correct
        }

        var position = 0
        while position < matches.count {
            let highlight = result(at: position)
            let first = position
            repeat {
                position += 1
            } while position < matches.count && result(at: position) == highlight
            visit(highlight, position - first)
        }
    }
}
