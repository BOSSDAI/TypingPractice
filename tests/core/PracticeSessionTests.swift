import Testing

@testable import TypingPractice

/// Tests scoring with confirmed text so the tests work with any input method.
@MainActor
struct PracticeSessionTests {
    @Test(
        "Backspace policy locks at the first key and unlocks on restart", arguments: [true, false])
    func lockBackspacePolicy(disabled: Bool) {
        let session = PracticeSession(passageText: "清晨")
        session.setBackspaceDisabled(disabled)

        session.recordKeystroke()
        session.setBackspaceDisabled(!disabled)
        #expect(session.isBackspaceDisabled == disabled)

        session.togglePause()
        session.setBackspaceDisabled(!disabled)
        #expect(session.isBackspaceDisabled == disabled)

        session.togglePause()
        session.updateCommittedText("清晨")
        session.setBackspaceDisabled(!disabled)
        #expect(session.isBackspaceDisabled == disabled)

        session.restartAttempt()
        session.setBackspaceDisabled(!disabled)
        #expect(session.isBackspaceDisabled == !disabled)
    }

    @Test("Clearing all committed text does not reset the editing rule")
    func keepPolicyAfterDeletion() {
        let session = PracticeSession(passageText: "清晨")
        session.updateCommittedText("清")

        session.updateCommittedText("")
        session.setBackspaceDisabled(true)

        #expect(!session.isBackspaceDisabled)
    }

    @Test("Loading a passage keeps one newline between nonblank lines")
    func normalizePassageLines() {
        let passageText = "\n清晨，\r\n阳光\n\n穿过\r树叶。\u{2028} \t\n  Hello world\n\n"

        let session = PracticeSession(passageText: passageText)

        #expect(session.passage.text == "清晨，\n阳光\n穿过\n树叶。\n  Hello world")
    }

    @Test("Manual passages are simplified without changing what the user types")
    func simplifyManualPassage() {
        let session = PracticeSession(passageText: "繁體，简体。\n\n  Swift 123！")

        #expect(session.passage.text == "繁体，简体。\n  Swift 123！")

        session.updateCommittedText("繁體")

        #expect(session.committedText == "繁體")
        #expect(session.correctCharacterCount == 1)
    }

    @Test("A newline counts as one character when scoring a passage")
    func scoreMultilinePassage() {
        let session = PracticeSession(passageText: "你\r\n\n好")

        session.updateCommittedText("你\n")

        #expect(session.cursorPosition == 2)
        #expect(!session.isCompleted)

        session.updateCommittedText("你\n好")

        #expect(session.isCompleted)
        #expect(session.correctCharacterCount == 3)
    }

    @Test("Pausing before the first keystroke has no effect")
    func ignorePauseBeforeStart() {
        let session = PracticeSession(passageText: "你好")

        session.togglePause()

        #expect(!session.isPaused)
    }

    @Test("A paused attempt ignores keystrokes and committed text")
    func ignorePausedInput() {
        let session = PracticeSession(passageText: "你好")
        session.recordKeystroke()
        session.updateCommittedText("你")
        session.togglePause()

        session.recordKeystroke()
        session.updateCommittedText("你好")

        #expect(session.committedText == "你")
        #expect(session.makeStatisticsSnapshot().totalKeystrokeCount == 1)
    }

    @Test("Elapsed time freezes during a pause and excludes the break after resuming")
    func excludePausedDuration() {
        let session = PracticeSession(passageText: "你好")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)

        session.togglePause(at: start + .seconds(2))
        let paused = session.makeStatisticsSnapshot(at: start + .seconds(5))

        #expect(paused.elapsedTime == .seconds(2))

        // After eight seconds paused, only one more second of typing should count.
        session.togglePause(at: start + .seconds(10))
        session.updateCommittedText("你好", at: start + .seconds(11))

        #expect(session.makeStatisticsSnapshot().elapsedTime == .seconds(3))
    }

    @Test("A completed attempt cannot be paused")
    func ignorePauseAfterCompletion() {
        let session = PracticeSession(passageText: "你好")
        session.updateCommittedText("你好")

        session.togglePause()

        #expect(!session.isPaused)
    }

    @Test("Restarting a paused attempt clears the pause and resets the timer")
    func restartPausedAttempt() {
        let session = PracticeSession(passageText: "你好")
        session.recordKeystroke()
        session.togglePause()

        session.restartAttempt()

        #expect(!session.isPaused)
        #expect(session.makeStatisticsSnapshot().elapsedTime == .zero)
    }

    @Test("The session remembers mistakes after deletion until the user restarts")
    func preserveMistakeHistory() {
        let session = PracticeSession(passageText: "清晨，阳光")

        // Keep the position of a deleted mistake so the corrected character can be highlighted.
        session.updateCommittedText("清城")
        session.updateCommittedText("清")
        session.updateCommittedText("清晨，")

        #expect(session.positionsEverIncorrect == [1])
        #expect(session.makeStatisticsSnapshot().calculateAccuracy() == 1)

        // A later correction adds a second position without losing the first.
        session.updateCommittedText("清晨，洋")
        session.updateCommittedText("清晨，阳光")

        #expect(session.positionsEverIncorrect == [1, 3])
        #expect(session.correctCharacterCount == 5)

        session.restartAttempt()

        #expect(session.positionsEverIncorrect.isEmpty)
    }

    @Test("Backspacing committed text or canceling an IME edit leaves no composition highlight")
    func discardCompositionHighlight() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清")
        session.recordKeystroke(isBackspace: true)
        session.updateCommittedText("")
        session.updateCommittedText("清")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.discardPendingKeystrokes()

        session.updateCommittedText("清晨")

        #expect(session.positionsEditedBeforeCommit.isEmpty)
    }

    @Test("Moving away from erased IME text cancels its edit marker")
    func leaveErasedComposition() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.finishUnmarkedKey()

        session.movePassageCursor(to: 0)
        session.movePassageCursor(to: 1)
        session.updateCommittedText("清晨")

        #expect(session.positionsEditedBeforeCommit.isEmpty)
    }

    @Test("Editing an IME composition in the middle leaves unchanged trailing text unmarked")
    func replaceCompositionInMiddle() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清阳")
        session.recordKeystroke(isBackspace: true, isComposing: true)

        session.updateCommittedText("清晨阳")

        #expect(session.positionsEditedBeforeCommit == [1])
    }

    @Test("Identical letters on either side do not move the IME edit", arguments: [0, 1])
    func insertRepeatedCharacter(at position: Int) {
        let session = PracticeSession(passageText: "人人好")
        session.updateCommittedText("人")
        session.movePassageCursor(to: position)
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.recordKeystroke()
        let tail = 1 - position

        session.replaceCommittedSuffix(
            removing: tail, with: tail == 1 ? "人人" : "人", unchangedTrailingCount: tail)

        #expect(session.positionsEditedBeforeCommit == [position])
        #expect(
            session.mistakeTerms == [
                MistakeTerm(
                    text: "人", range: position..<(position + 1), mistakePositions: [position])
            ])
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }

    @Test("A revised composition marks the entire confirmed phrase, including an unchanged prefix")
    func replaceCompositionAsPhrase() {
        let session = PracticeSession(passageText: "喜好春天")
        session.updateCommittedText("喜号春")
        session.recordKeystroke(isBackspace: true, isComposing: true)

        session.replaceCommittedSuffix(removing: 3, with: "喜好春", unchangedTrailingCount: 1)

        #expect(session.positionsEditedBeforeCommit == [0, 1])
        #expect(session.positionsEverIncorrect == [1])
        #expect(
            session.mistakeTerms == [
                MistakeTerm(text: "喜好", range: 0..<2, mistakePositions: [0, 1])
            ])
    }

    @Test("Reconfirming the same phrase consumes the edit without crediting unchanged text")
    func recommitEditedPhrase() {
        let session = PracticeSession(passageText: "喜好春天")
        session.updateCommittedText("喜好")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.recordKeystroke()

        session.replaceCommittedSuffix(removing: 2, with: "喜好")
        session.replaceCommittedSuffix(removing: 0, with: "春")

        #expect(session.positionsEditedBeforeCommit == [0, 1])
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 0)
    }

    @Test("Deleting and retyping a mistake changes only subsequent results")
    func characterResultsAfterDeletion() {
        let session = PracticeSession(passageText: "春风又绿")
        session.updateCommittedText("春天")
        let initial = session.characterResults

        session.updateCommittedText("春")
        let deleted = session.characterResults
        session.updateCommittedText("春风")

        #expect(initial[1] == .incorrect)
        #expect(!deleted.hasMistakes)
        #expect(deleted.counts == [.correct: 1])
        #expect(session.characterResults.hasMistakes)
        #expect(session.characterResults[1] == .corrected)
    }

    @Test("Retry clears both committed and pending composition edits")
    func restartAfterCompositionEdit() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        session.updateCommittedText("清晨")
        session.recordKeystroke(isBackspace: true, isComposing: true)
        #expect(session.positionsEditedBeforeCommit == [0, 1])

        session.restartAttempt()
        session.updateCommittedText("清晨")

        #expect(session.positionsEditedBeforeCommit.isEmpty)
    }

    @Test("Only fully correct commits earn effective keystrokes")
    func creditCorrectCommits() {
        let session = PracticeSession(passageText: "中国人")

        for _ in 0..<4 {
            session.recordKeystroke()
        }
        session.updateCommittedText("中果")

        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 0)

        // Count only the keys for the replacement phrase, even though 中 was already correct.
        session.recordKeystroke(isBackspace: true)
        session.updateCommittedText("中")
        for _ in 0..<3 {
            session.recordKeystroke()
        }
        session.updateCommittedText("中国人")
        session.recordKeystroke(isBackspace: true)
        let stats = session.makeStatisticsSnapshot()

        #expect(stats.totalKeystrokeCount == 8)
        #expect(stats.effectiveKeystrokeCount == 3)
        #expect(stats.keystrokeEfficiency == 0.375)
        #expect(stats.backspaceCount == 1)
    }

    @Test("An unchanged editor update preserves pending keys for a middle replacement")
    func creditMiddleReplacement() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清城羊")
        session.recordKeystroke()
        session.recordKeystroke()

        session.updateCommittedText("清城羊")

        #expect(session.typingProgress.count == 1)
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 0)

        // The unchanged suffix is still wrong, but the replacement itself is correct.
        session.updateCommittedText("清晨羊")

        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 2)
        #expect(session.positionsEverIncorrect == [1, 2])
    }

    @Test("A deletion consumes pending keys without crediting the next commit")
    func discardKeysOnDeletion() {
        let session = PracticeSession(passageText: "清晨阳光")
        session.updateCommittedText("清晨晨")
        session.recordKeystroke()

        session.updateCommittedText("清晨")
        session.recordKeystroke()
        session.updateCommittedText("清晨阳")

        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }

    @Test("Canceled and erased composition keys count only toward total keystrokes")
    func discardComposition() {
        let session = PracticeSession(passageText: "你好")

        session.recordKeystroke()
        session.discardPendingKeystrokes()
        session.recordKeystroke()
        session.recordKeystroke()
        session.recordKeystroke(isBackspace: true)
        session.recordKeystroke()
        session.updateCommittedText("你好")
        let stats = session.makeStatisticsSnapshot()

        #expect(stats.totalKeystrokeCount == 5)
        #expect(stats.backspaceCount == 1)
        #expect(stats.effectiveKeystrokeCount == 2)
    }

    @Test("The first composition key starts timing before text is committed")
    func startTimingOnFirstKey() {
        let session = PracticeSession(passageText: "中国")
        let start = ContinuousClock.now

        session.recordKeystroke(at: start)
        let initialStatistics = session.makeStatisticsSnapshot(at: start)

        #expect(session.isRunning)
        #expect(initialStatistics.correctCharactersPerMinute == nil)
        #expect(initialStatistics.keystrokesPerCharacter == nil)
    }

    @Test("Progress records committed edits on the active clock and resets on retry")
    func recordTypingProgress() {
        let session = PracticeSession(passageText: "清晨阳光")
        let start = ContinuousClock.now

        session.recordKeystroke(at: start)
        session.recordKeystroke(at: start + .milliseconds(500))

        #expect(session.typingProgress.isEmpty)

        session.updateCommittedText("清晨", at: start + .seconds(1))
        session.updateCommittedText("清", at: start + .seconds(2))
        session.togglePause(at: start + .seconds(3))
        session.updateCommittedText("清城", at: start + .seconds(4))
        session.togglePause(at: start + .seconds(8))
        session.updateCommittedText("清晨阳光", at: start + .seconds(9))
        session.updateCommittedText("", at: start + .seconds(10))

        #expect(
            session.typingProgress == [
                TypingProgress(elapsedTime: .seconds(1), correctCharacterCount: 2),
                TypingProgress(elapsedTime: .seconds(2), correctCharacterCount: 1),
                TypingProgress(elapsedTime: .seconds(4), correctCharacterCount: 4),
            ])

        session.restartAttempt()

        #expect(session.typingProgress.isEmpty)
    }

    @Test("Completion freezes timing and scores even if more keys arrive")
    func freezeCompletedStatistics() {
        let session = PracticeSession(passageText: "中国")
        let start = ContinuousClock.now
        session.recordKeystroke(at: start)
        session.recordKeystroke(at: start + .milliseconds(250))

        session.updateCommittedText("中果", at: start + .seconds(2))
        session.recordKeystroke(at: start + .seconds(3))
        let result = session.makeStatisticsSnapshot(at: start + .seconds(20))

        #expect(!session.isRunning)
        #expect(result.elapsedTime == .seconds(2))
        #expect(result.correctCharactersPerMinute == 30)
        #expect(result.keystrokesPerSecond == 1)
        #expect(result.keystrokesPerCharacter == 1)
        #expect(result.errorCount == 1)
        #expect(result.errorRate == 0.5)
    }

    @Test("Restarting clears elapsed time, errors and keystroke statistics")
    func resetAttemptStatistics() {
        let session = PracticeSession(passageText: "中国")
        session.recordKeystroke()
        session.updateCommittedText("中")
        session.recordKeystroke(isBackspace: true)
        session.updateCommittedText("")
        session.recordKeystroke()
        session.updateCommittedText("中果")

        session.restartAttempt()
        let reset = session.makeStatisticsSnapshot()

        #expect(reset.elapsedTime == .zero)
        #expect(reset.committedCharacterCount == 0)
        #expect(reset.correctCharacterCount == 0)
        #expect(reset.totalKeystrokeCount == 0)
        #expect(reset.backspaceCount == 0)
        #expect(reset.effectiveKeystrokeCount == 0)
        #expect(reset.keystrokeEfficiency == nil)
        #expect(reset.errorCount == 0)
        #expect(reset.errorRate == nil)
    }

    @Test("Corrections preserve keystroke totals and millisecond timing")
    func retainCorrectionTiming() {
        let session = PracticeSession(passageText: "你好")
        let start = ContinuousClock.now

        session.recordKeystroke(at: start)
        session.updateCommittedText("你", at: start)
        session.recordKeystroke(at: start + .milliseconds(100))
        session.updateCommittedText("", at: start + .milliseconds(100))
        session.recordKeystroke(at: start + .milliseconds(200))
        session.updateCommittedText("你好", at: start + .milliseconds(1234))
        let stats = session.makeStatisticsSnapshot()

        #expect(stats.elapsedTime == .milliseconds(1234))
        #expect(stats.keystrokesPerCharacter == 1.5)
        #expect(stats.errorCount == 0)
    }

    @Test("Deleting a mismatch restores accuracy before completion")
    func rescoreEditedText() {
        let session = PracticeSession(passageText: "中国人")

        let initialAccuracy = session.makeStatisticsSnapshot().calculateAccuracy()

        #expect(initialAccuracy == nil)

        // Removing the mismatch restores accuracy before the passage is complete.
        session.updateCommittedText("中果")

        #expect(session.makeStatisticsSnapshot().calculateAccuracy() == 0.5)

        session.updateCommittedText("中")

        #expect(session.makeStatisticsSnapshot().calculateAccuracy() == 1)
        #expect(!session.isCompleted)

        session.updateCommittedText("中国人")

        #expect(session.correctCharacterCount == 3)
        #expect(session.isCompleted)
    }

    @Test("Characters beyond the passage length count as errors")
    func countOverflowErrors() {
        let session = PracticeSession(passageText: "中国")

        session.updateCommittedText("中国人民")
        let statistics = session.makeStatisticsSnapshot()

        #expect(statistics.committedCharacterCount == 4)
        #expect(statistics.correctCharacterCount == 2)
        #expect(statistics.errorCount == 2)
        #expect(session.isCompleted)
        #expect(statistics.calculateAccuracy() == 0.5)
    }

    @Test("Editing a completed attempt cannot change its score")
    func ignoreEditsAfterCompletion() {
        let session = PracticeSession(passageText: "你好")

        session.updateCommittedText("你号")
        session.updateCommittedText("你好")

        #expect(session.makeStatisticsSnapshot().calculateAccuracy() == 0.5)
    }

    @Test("Restarting clears the input and score while keeping the passage")
    func retainPassageOnRestart() {
        let session = PracticeSession(passageText: "你好")
        session.updateCommittedText("你号")

        session.restartAttempt()

        #expect(session.passage.text == "你好")
        #expect(session.committedText.isEmpty)
        #expect(session.correctCharacterCount == 0)
        #expect(!session.isCompleted)
    }

    @Test("A multi-scalar emoji advances the cursor by one character")
    func countGraphemeClusters() {
        let session = PracticeSession(passageText: "👩‍💻好")

        session.updateCommittedText("👩‍💻")

        #expect(session.correctCharacterCount == 1)
        #expect(session.cursorPosition == 1)
        #expect(!session.isCompleted)
    }

    @Test("Replacing an incorrect suffix updates highlighting and cursor position")
    func updatePassageFeedback() {
        let session = PracticeSession(passageText: "清晨，阳光")

        session.updateCommittedText("清城，")

        #expect(session.currentCorrectnessByPosition == [true, false, true])
        #expect(session.cursorPosition == 3)

        // Replacing the wrong text at the end updates both the highlights and the cursor.
        session.updateCommittedText("清晨")

        #expect(session.currentCorrectnessByPosition == [true, true])
        #expect(session.cursorPosition == 2)
    }

    @Test(
        "A suffix edit scores the same as replacing the whole input",
        arguments: [
            ("清城", 0, "阳光"),
            ("清城", 1, ""),
            ("清城羊", 2, "晨羊"),
            ("清阳光", 2, "晨阳光"),
            ("清晨晨阳", 3, "晨阳"),
            ("清晨", 0, "阳光。多"),
            ("清晨", 1, "晨"),
        ])
    func scoreSuffixEdit(initial: String, removed: Int, replacement: String) {
        let session = PracticeSession(passageText: "清晨阳光。")
        let reference = PracticeSession(passage: session.passage)
        let start = ContinuousClock.now
        session.updateCommittedText(initial, at: start)
        reference.updateCommittedText(initial, at: start)
        session.recordKeystroke(at: start)
        reference.recordKeystroke(at: start)
        let finish = start + .seconds(1)

        session.replaceCommittedSuffix(removing: removed, with: replacement, at: finish)
        reference.updateCommittedText(String(initial.dropLast(removed)) + replacement, at: finish)

        #expect(session.committedText == reference.committedText)
        #expect(session.currentCorrectnessByPosition == reference.currentCorrectnessByPosition)
        #expect(session.positionsEverIncorrect == reference.positionsEverIncorrect)
        #expect(session.cursorPosition == reference.cursorPosition)
        #expect(session.typingProgress == reference.typingProgress)
        #expect(session.committedCharacterCount == reference.committedCharacterCount)
        #expect(
            session.makeStatisticsSnapshot(at: finish).effectiveKeystrokeCount
                == reference.makeStatisticsSnapshot(at: finish).effectiveKeystrokeCount)
    }

    @Test(
        "An appended modifier can change the preceding character without adding a position",
        arguments: [("e", "\u{301}", "é"), ("👩", "\u{200D}💻", "👩‍💻")])
    func mergeAppendedScalars(base: String, modifier: String, expected: String) {
        let session = PracticeSession(passageText: "清" + expected + "晨")
        session.updateCommittedText("清" + base)
        session.recordKeystroke()

        session.replaceCommittedSuffix(removing: 0, with: modifier)

        #expect(session.committedText == "清" + expected)
        #expect(session.currentCorrectnessByPosition == [true, true])
        #expect(session.positionsEverIncorrect == [1])
        #expect(session.cursorPosition == 2)
        #expect(session.correctCharacterCount == 2)
        #expect(!session.isCompleted)
        #expect(session.makeStatisticsSnapshot().effectiveKeystrokeCount == 1)
    }

    @Test("Moving the cursor leaves the score unchanged")
    func preserveScoreOnCursorMove() {
        let session = PracticeSession(passageText: "清晨，阳光")
        session.updateCommittedText("清城，")

        session.movePassageCursor(to: 1)

        #expect(session.cursorPosition == 1)
        #expect(session.correctCharacterCount == 2)
    }

    @Test("The cursor stays at the end after completion")
    func lockCompletedCursor() {
        let session = PracticeSession(passageText: "清晨，阳光")
        session.updateCommittedText("清晨，阳光")

        session.movePassageCursor(to: 0)

        #expect(session.cursorPosition == session.passage.characterCount)
    }

    @Test("Restarting clears character feedback and returns the cursor to the start")
    func resetPassageFeedback() {
        let session = PracticeSession(passageText: "清晨，阳光")
        session.updateCommittedText("清晨，阳光")

        session.restartAttempt()

        #expect(session.currentCorrectnessByPosition.isEmpty)
        #expect(session.cursorPosition == 0)
    }
}
