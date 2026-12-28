import SwiftUI

/// Assigns one background to each continuous run of the same typing result.
struct PassageHighlighter {
    let correct: Color
    let incorrect: Color
    let corrected: Color

    init(colorScheme: ColorScheme) {
        let opacity = colorScheme == .dark ? 0.36 : 0.26
        correct = .green.opacity(opacity)
        incorrect = .red.opacity(opacity)
        corrected = .indigo.opacity(colorScheme == .dark ? 0.43 : 0.26)
    }

    /// Highlights confirmed characters, leaving the untyped suffix unstyled.
    ///
    /// - Parameter session: The original text, current matches and positions ever mistyped.
    /// - Returns: The entire passage, indexed by Swift characters just like the score.
    func highlight(_ session: PracticeSession) -> AttributedString {
        let matches = session.currentCorrectnessByPosition
        let mistakes = session.positionsEverIncorrect
        func background(at position: Int) -> Color {
            guard matches[position] else { return incorrect }
            return mistakes.contains(position) ? corrected : correct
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
