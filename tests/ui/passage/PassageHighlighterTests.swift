import SwiftUI
import Testing

@testable import TypingPractice

@MainActor
struct PassageHighlighterTests {
    @Test(
        "Corrected characters keep their own color across cursor moves",
        arguments: [ColorScheme.light, .dark])
    func highlightCorrections(scheme: ColorScheme) {
        let session = PracticeSession(passageText: "春风又绿江南岸")
        let highlighter = PassageHighlighter(colorScheme: scheme)
        session.updateCommittedText("春天又红江北")
        session.updateCommittedText("春风又红江北")
        session.movePassageCursor(to: 1)

        let text = highlighter.highlight(session)

        #expect(
            text.runs.map(\.backgroundColor) == [
                highlighter.correct, highlighter.corrected, highlighter.correct,
                highlighter.incorrect, highlighter.correct, highlighter.incorrect, nil,
            ])
    }

    @Test(
        "Only correct characters edited before commit are cyan",
        arguments: [ColorScheme.light, .dark])
    func highlightCompositionEdits(scheme: ColorScheme) {
        let session = PracticeSession(passageText: "清晨阳光好")
        let highlighter = PassageHighlighter(colorScheme: scheme)
        session.updateCommittedText("清城")
        session.recordKeystroke(isBackspace: true)
        session.updateCommittedText("清")
        session.recordKeystroke()
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.recordKeystroke()
        session.updateCommittedText("清晨阳广")

        let text = highlighter.highlight(session)
        let counts = PassageHighlighter.counts(in: session)

        #expect(counts == [.correct: 1, .editedBeforeCommit: 1, .corrected: 1, .incorrect: 1])
        #expect(
            text.runs.map(\.backgroundColor) == [
                highlighter.correct, highlighter.corrected, highlighter.editedBeforeCommit,
                highlighter.incorrect, nil,
            ])
        #expect(session.makeStatisticsSnapshot().errorCount == 1)
    }

    @Test("Completed legend counts combine separate runs and count composed characters once")
    func countHighlightsAfterCompletion() {
        let session = PracticeSession(passageText: "👩‍💻清晨，阳光明媚")
        session.updateCommittedText("👩‍💻青")
        session.updateCommittedText("👩‍💻")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.updateCommittedText("👩‍💻清晨")
        session.updateCommittedText("👩‍💻清晨，阳光明妹")

        let counts = PassageHighlighter.counts(in: session)

        #expect(counts == [.correct: 5, .editedBeforeCommit: 1, .corrected: 1, .incorrect: 1])
    }

    @Test("A run spans line breaks and grapheme clusters, including after a deletion")
    func highlightComposedCharacters() {
        let session = PracticeSession(passageText: "𠮷👩‍💻\ne\u{301}天")
        let highlighter = PassageHighlighter(colorScheme: .light)
        session.updateCommittedText("𠮷👩‍💻\né")
        session.replaceCommittedSuffix(removing: 1, with: "")

        let text = highlighter.highlight(session)

        #expect(String(text.characters) == session.passage.text)
        #expect(text.runs.map { text[$0.range].characters.count } == [3, 2])
        #expect(text.runs.map(\.backgroundColor) == [highlighter.correct, nil])
    }

    @Test("A long correct passage stays one run even with extra input on completion")
    func highlightCompletedPassage() {
        let passage = String(repeating: "字", count: 3_000)
        let session = PracticeSession(passageText: passage)
        session.updateCommittedText(passage + "余")
        let highlighter = PassageHighlighter(colorScheme: .dark)

        let text = highlighter.highlight(session)

        #expect(PassageHighlighter.counts(in: session) == [.correct: 3_000])
        #expect(text.runs.map(\.backgroundColor) == [highlighter.correct])
        #expect(text.characters.count == 3_000)
    }
}
