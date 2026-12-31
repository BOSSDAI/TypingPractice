import Testing

@testable import TypingPractice

@MainActor
struct PracticeWorkspaceTests {
    @Test("History pauses a live attempt without unlocking its editing rule or recording it")
    func showHistory() throws {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("今天")
        workspace.session.setBackspaceDisabled(true)
        workspace.session.updateCommittedText("今")

        workspace.selectSection(.history)
        workspace.session.setBackspaceDisabled(false)

        #expect(workspace.session.isPaused)
        #expect(workspace.session.isBackspaceDisabled)
        #expect(try workspace.history(period: .all, mode: .all).entries.isEmpty)

        workspace.selectSection(.practice)
        workspace.session.togglePause()
        workspace.session.updateCommittedText("今天")
        workspace.selectSection(.history)

        let rows = try workspace.history(period: .all, mode: .all).entries
        #expect(rows.count == 1)
        #expect(rows.first?.attempt.isBackspaceDisabled == true)
    }

    @Test("The workspace opens in practice and cannot navigate away from a passage dialog")
    func keepPassageDialogActive() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.passageDialog = .builtIn

        workspace.selectSection(.mistakeBook)

        #expect(workspace.section == .practice)
        #expect(workspace.passageDialog == .builtIn)
    }

    @Test("Practicing a selection starts immediately with no dialog or separator characters")
    func startSelectedTerms() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("原来的练习")
        workspace.session.updateCommittedText("原来")
        workspace.selectSection(.mistakeBook)
        let previousAttempt = workspace.attemptID

        workspace.practiceSelectedTerms(["喜好", "韵", "風景"])

        #expect(workspace.section == .practice)
        #expect(workspace.passageDialog == nil)
        #expect(workspace.attemptID == previousAttempt + 1)
        #expect(workspace.session.committedText.isEmpty)
        #expect(workspace.session.passage.text == "喜好韵風景")
        #expect(workspace.session.passageCharacterCount == 5)

        workspace.session.updateCommittedText("喜好韵風景")

        #expect(workspace.session.correctCharacterCount == 5)
    }

    @Test("An empty selection leaves the current exercise intact")
    func ignoreEmptySelection() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.selectSection(.mistakeBook)
        let session = workspace.session

        workspace.practiceSelectedTerms([])

        #expect(workspace.section == .mistakeBook)
        #expect(workspace.session === session)
    }

    @Test("Restart keeps the shuffled word boundaries and restore resets them")
    func restartMixedDrill() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.practiceSelectedTerms(["喜好", "韵"])

        workspace.shufflePassage()
        workspace.restartAttempt()

        #expect(workspace.session.passage.practiceTerms == ["韵", "喜好"])
        #expect(workspace.session.passage.text == "韵喜好")

        workspace.restoreOriginalOrder()

        #expect(workspace.session.passage.practiceTerms == ["喜好", "韵"])
        #expect(workspace.session.passage.text == "喜好韵")
    }

    @Test("Visiting the mistake book preserves an existing pause")
    func preserveManualPause() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("练习")
        workspace.session.updateCommittedText("练")
        workspace.session.togglePause()

        workspace.selectSection(.mistakeBook)
        workspace.selectSection(.practice)

        #expect(workspace.session.isPaused)
    }

    @Test("Pause and resume are available only during an unfinished attempt")
    func enablePauseDuringAttempt() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("练习")
        #expect(!workspace.canTogglePause)

        workspace.session.updateCommittedText("练")

        #expect(workspace.canTogglePause)

        workspace.session.togglePause()

        #expect(workspace.canTogglePause)

        workspace.session.togglePause()
        workspace.session.updateCommittedText("练习")

        #expect(!workspace.canTogglePause)
    }

    @Test("Retry keeps the shuffled order and restore returns to the original passage")
    func restartShuffledAttempt() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("甲乙")
        workspace.shufflePassage()
        let shuffledAttempt = workspace.attemptID
        workspace.session.updateCommittedText("乙")

        workspace.restartAttempt()

        #expect(workspace.session.passage.text == "乙甲")
        #expect(workspace.session.committedText.isEmpty)
        #expect(workspace.attemptID == shuffledAttempt + 1)

        workspace.restoreOriginalOrder()

        #expect(workspace.session.passage.text == "甲乙")
        #expect(!workspace.session.passage.isShuffled)
        #expect(workspace.attemptID == shuffledAttempt + 2)
    }

    @Test("Unavailable ordering commands leave the current attempt intact")
    func ignoreUnavailableOrderingCommands() {
        let workspace = PracticeWorkspace.forTesting()
        workspace.loadPassage("甲甲")
        workspace.session.updateCommittedText("甲")
        let attempt = workspace.attemptID

        workspace.shufflePassage()
        workspace.restoreOriginalOrder()

        #expect(workspace.session.committedText == "甲")
        #expect(workspace.attemptID == attempt)
    }
}
