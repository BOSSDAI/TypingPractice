import CoreGraphics
import Testing

@testable import TypingPractice

@MainActor
struct MistakeReviewDraftTests {
    @Test("The real review uses final commits and drops unrelated Han runs in mixed input")
    func reviewFinalCommits() {
        let session = PracticeSession(passageText: "喜好，甲A乙。")
        session.updateCommittedText("喜号")
        session.updateCommittedText("")
        session.updateCommittedText("喜好")
        session.updateCommittedText("喜好，甲B丙！")

        let draft = MistakeReviewDraft(session: session)

        #expect(draft.includedTerms == ["喜好", "乙"])
        #expect(draft.highlights == [1: .corrected, 5: .incorrect])
    }

    @Test("A punctuation or Latin mistake alone does not suggest nearby Han text")
    func ignoreNonHanMistakes() {
        let session = PracticeSession(passageText: "山A水。")
        session.updateCommittedText("山B水！")

        let draft = MistakeReviewDraft(session: session)

        #expect(draft.selections.isEmpty)
    }

    @Test("A drill keeps the selected units across IME commits and excludes clean terms")
    func reviewDrill() {
        let session = PracticeSession(passage: Passage(practiceTerms: ["喜好", "山", "水"]))
        session.updateCommittedText("喜")
        session.updateCommittedText("喜号山谁")

        let draft = MistakeReviewDraft(session: session)

        #expect(draft.includedTerms == ["喜好", "水"])
    }

    @Test("A single commit cannot join adjacent single-character drill mistakes")
    func reviewSingleCharacters() {
        let session = PracticeSession(passage: Passage(practiceTerms: ["山", "水"]))
        session.updateCommittedText("三谁")

        let draft = MistakeReviewDraft(session: session)

        #expect(draft.includedTerms == ["山", "水"])
    }

    #if DEBUG
    @Test("The finished sample covers all error modes, repeated terms and ignored errors")
    func reviewExample() {
        let example = MistakeReviewExample.makeAttempt()

        let draft = MistakeReviewDraft(session: example.session, suggestions: example.suggestions)

        #expect(example.session.isCompleted)
        #expect(
            draft.includedTerms == [
                "清晨", "到", "长", "冷", "地方", "喜欢读书", "喜好", "广播", "金色", "地方", "再见",
            ])
        #expect(Set(draft.highlights.values) == [.incorrect, .corrected, .editedBeforeCommit])
        #expect(draft.highlights[1] == .corrected)
        #expect(draft.highlights[draft.characters.count - 1] == .incorrect)
        #expect(
            draft.highlights.count
                < example.session.positionsEverIncorrect.union(
                    example.session.positionsEditedBeforeCommit
                ).count)
    }

    @Test(
        "Each switch limits outlines and the confirmation to its own mistake type",
        arguments: [
            (PassageHighlight.editedBeforeCommit, ["长", "广播", "地方"]),
            (.corrected, ["清晨", "冷", "地方", "喜欢读书", "喜好"]),
            (.incorrect, ["到", "金色", "再见"]),
        ])
    func isolateMode(mode: PassageHighlight, expected: [String]) {
        var draft = MistakeReviewExample.makeDraft()

        draft.enabledModes = [mode]

        #expect(draft.includedTerms == expected)
        #expect(draft.visibleSelections.count == expected.count)
    }

    @Test("Filtering preserves a resize, a manual exclusion and the undo history")
    func restoreFilteredEdits() {
        var draft = MistakeReviewExample.makeDraft()
        draft.apply(draft.resizing(0, edge: .left, to: 1))
        draft.toggle(1)

        draft.enabledModes.removeAll()
        #expect(draft.includedTerms.isEmpty)
        #expect(draft.visibleSelections.isEmpty)
        draft.enabledModes.insert(.corrected)

        #expect(draft.visibleSelections.first?.range == 1..<2)
        #expect(!draft.includedTerms.contains("晨"))
        draft.undo()
        #expect(draft.includedTerms.first == "晨")
        #expect(draft.enabledModes == [.corrected])
    }
    #endif

    @Test("A merged selection remains until all its mistake types are off")
    func filterMergedTerm() {
        let session = PracticeSession(passageText: "到长野")
        session.updateCommittedText("道")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.updateCommittedText("道长")
        session.updateCommittedText("道长野")
        var draft = MistakeReviewDraft(session: session, suggestions: [0..<1, 1..<2])

        draft.enabledModes = [.incorrect]
        #expect(draft.resizing(0, edge: .right, to: 2) == draft.selections)
        draft.enabledModes.insert(.editedBeforeCommit)
        draft.apply(draft.resizing(0, edge: .right, to: 2))
        draft.enabledModes = [.editedBeforeCommit]

        #expect(draft.includedTerms == ["到长"])
        draft.enabledModes = [.corrected]
        #expect(draft.includedTerms.isEmpty)
        draft.enabledModes = [.incorrect]
        draft.split(0, at: 1)
        #expect(draft.includedTerms == ["到"])
    }

    @Test("Mixed suggestions split at non-Han text, including emoji and line breaks")
    func selectOnlyHanCharacters() {
        let passage = "甲，𠮷乙 A3丁\n戊👩‍💻己〇"
        let session = PracticeSession(passage: Passage(builtInText: passage))
        session.updateCommittedText(passage)

        let draft = MistakeReviewDraft(session: session, suggestions: [0..<passage.count])

        #expect(draft.includedTerms == ["甲", "𠮷乙", "丁", "戊", "己〇"])
        #expect(draft.selections.map(\.id) == [0, 2, 7, 9, 11])
    }

    @Test(
        "Extending in either direction stops at punctuation, numbers or a paragraph",
        arguments: ["，", "3", "A", " ", "\n", "🙂"])
    func stopAtSeparator(separator: String) {
        let draft = makeDraft("去长野" + separator + "看日落", [1..<2, 5..<6])

        let left = draft.resizing(5, edge: .left, to: -1)
        let right = draft.resizing(1, edge: .right, to: 100)

        #expect(left.last?.range == 4..<6)
        #expect(right.first?.range == 1..<3)
        #expect(draft.includedTerms == ["长", "日"])
    }

    @Test("Only a crossed boundary merges terms, and the whole drag is one undo step")
    func mergeAndUndo() {
        var draft = makeDraft("我喜欢读书", [1..<3, 3..<5])
        let original = draft.selections
        #expect(draft.resizing(1, edge: .right, to: 3) == original)

        let preview = draft.resizing(1, edge: .right, to: 4)
        #expect(draft.selections == original)
        draft.apply(preview)

        #expect(draft.includedTerms == ["喜欢读书"])
        draft.undo()
        #expect(draft.selections == original)
        #expect(!draft.canUndo)
    }

    @Test("A split, exclusion and restore preserve the chosen boundaries")
    func splitAndRestore() {
        var draft = makeDraft("喜欢读书", [0..<4])

        draft.split(0, at: 2)
        draft.toggle(2)

        #expect(draft.includedTerms == ["喜欢"])
        #expect(draft.selections[1].range == 2..<4)
        draft.toggle(2)
        #expect(draft.includedTerms == ["喜欢", "读书"])
        draft.reset()
        #expect(draft.includedTerms == ["喜欢读书"])
        draft.undo()
        #expect(draft.includedTerms == ["喜欢", "读书"])
    }

    @Test("Handles stop at one character and a disabled term keeps its range")
    func clampHandles() {
        var draft = makeDraft("清晨", [0..<2])

        let left = draft.resizing(0, edge: .left, to: 10)
        let right = draft.resizing(0, edge: .right, to: -1)

        #expect(left.first?.range == 1..<2)
        #expect(right.first?.range == 0..<1)
        draft.apply(left)
        draft.toggle(1)
        #expect(draft.includedTerms.isEmpty)
        #expect(draft.resizing(1, edge: .left, to: 0) == draft.selections)
        draft.toggle(1)
        #expect(draft.includedTerms == ["晨"])
    }

    @Test("Each omission can be folded in place without changing another gap or a manual edit")
    func foldOmissionsIndependently() throws {
        var draft = makeDraft(String(repeating: "字", count: 31), [15..<16])
        draft.toggle(15)
        let compact = ReviewPassageLayout(draft: draft, width: 220, fontSize: 19)
        let first = try #require(compact.omissionButtons.first)
        let last = try #require(compact.omissionButtons.last)

        draft.toggleOmission(first.range)
        draft.toggleOmission(last.range)
        let expanded = ReviewPassageLayout(draft: draft, width: 220, fontSize: 19)
        draft.toggleOmission(first.range)
        let partial = ReviewPassageLayout(draft: draft, width: 220, fontSize: 19)

        #expect(expanded.omissionButtons.first?.frame == first.frame)
        #expect(expanded.cells.map(\.id) == Array(draft.characters.indices))
        #expect(partial.cells.filter(\.isOmission).map(\.range) == [first.range])
        #expect(draft.expanded == [last.id])
        #expect(draft.includedTerms.isEmpty)
        draft.undo()
        #expect(draft.includedTerms == ["字"])
    }

    @Test("Five context characters remain at both edges of a collapsed gap")
    func revealOmission() {
        var draft = makeDraft(String(repeating: "字", count: 20), [0..<1, 19..<20])
        let compact = ReviewPassageLayout(draft: draft, width: 640, fontSize: 19)
        #expect(compact.cells.filter(\.isOmission).map(\.range) == [6..<14])

        draft.apply(draft.resizing(0, edge: .right, to: 8))
        let expanded = ReviewPassageLayout(draft: draft, width: 640, fontSize: 19)

        #expect(expanded.cells.count == 20)
        #expect(expanded.omissionButtons.isEmpty)
        draft.toggleOmission(6..<14)
        #expect(draft.expanded == [6])
        draft.reset()
        #expect(draft.expanded.isEmpty)
        draft.undo()
        #expect(draft.expanded == [6])
    }

    @Test("Wrapped selection fragments snap to the original character offsets")
    func snapAcrossLines() throws {
        let draft = makeDraft("甲乙丙丁戊己", [1..<5])
        let layout = ReviewPassageLayout(draft: draft, width: 69, fontSize: 19)

        let parts = layout.segments(for: draft.selections)

        #expect(parts.map(\.id) == [1, 3])
        #expect(parts.map(\.selection.id) == [1, 1])
        let last = try #require(parts.last?.frame)
        #expect(layout.boundary(at: .init(x: last.minX, y: last.midY)) == 3)
        #expect(layout.boundary(at: .init(x: last.maxX, y: last.midY)) == 5)
    }

    private func makeDraft(_ text: String, _ suggestions: [Range<Int>]) -> MistakeReviewDraft {
        let session = PracticeSession(passage: Passage(builtInText: text))
        session.updateCommittedText(text)
        return MistakeReviewDraft(session: session, suggestions: suggestions)
    }
}
