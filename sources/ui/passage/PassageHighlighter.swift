import SwiftUI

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

    /// Highlights confirmed characters, leaving the untyped suffix unstyled.
    ///
    /// - Parameter session: The original text, current matches and positions ever mistyped.
    /// - Returns: The entire passage, indexed by Swift characters just like the score.
    func highlight(_ session: PracticeSession) -> AttributedString {
        let matches = session.currentCorrectnessByPosition
        let mistakes = session.positionsEverIncorrect
        let compositionEdits = session.positionsEditedBeforeCommit
        func background(at position: Int) -> Color {
            guard matches[position] else { return incorrect }
            if mistakes.contains(position) { return corrected }
            return compositionEdits.contains(position) ? editedBeforeCommit : correct
        }

        var text = AttributedString(session.passage.text)
        var runStart = text.startIndex
        var position = 0
        while position < matches.count {
            let color = background(at: position)
            let first = position
            repeat {
                position += 1
            } while position < matches.count && background(at: position) == color

            let runEnd = text.characters.index(runStart, offsetBy: position - first)
            text[runStart..<runEnd].backgroundColor = color
            runStart = runEnd
        }
        return text
    }
}
