import SwiftUI

extension CharacterResult {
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
    func color(for highlight: CharacterResult) -> Color {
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
        session.characterResults.forEachRun { highlight, length in
            let runEnd = text.characters.index(runStart, offsetBy: length)
            text[runStart..<runEnd].backgroundColor = color(for: highlight)
            runStart = runEnd
        }
        return text
    }
}
