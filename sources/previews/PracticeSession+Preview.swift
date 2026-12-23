#if DEBUG
extension PracticeSession {
    /// Builds a paused attempt for the reference and statistics previews.
    static func makePreviewSession() -> PracticeSession {
        let session = PracticeSession(referenceText: PracticeConfiguration.initialPassage)
        let startTime = ContinuousClock.now
        let simulatedElapsedTime: Duration = .seconds(4)
        let simulatedFirstCharacterKeystrokeCount = 4

        // Model a full Wubi code for 清. The IME commits one character after several keys.
        for _ in 0..<simulatedFirstCharacterKeystrokeCount {
            session.recordKeystroke(at: startTime)
        }
        session.updateCommittedText("清", at: startTime)

        // Later commits use one sample key each. Each string is the entire editor contents.
        // Type 城 instead of 晨, then erase it so the session remembers the mistake.
        session.recordKeystroke(at: startTime)
        session.updateCommittedText("清城", at: startTime)
        session.recordKeystroke(isBackspace: true, at: startTime)
        session.updateCommittedText("清", at: startTime)

        // Correct 晨 in a phrase so its highlight differs from first-try matches.
        session.recordKeystroke(at: startTime)
        session.updateCommittedText("清晨，阳光", at: startTime)

        // Leave 川 in place of 穿 to show an unresolved error alongside the correction.
        session.recordKeystroke(at: startTime)
        session.updateCommittedText("清晨，阳光川", at: startTime)

        // Advance the clock once and pause so speed and elapsed time stay stable in previews.
        session.togglePause(at: startTime + simulatedElapsedTime)
        return session
    }

    /// Finishes a short passage with a fixed elapsed time so both rate buttons show values.
    static func makeCompletedPreviewSession() -> PracticeSession {
        let session = PracticeSession(referenceText: "清晨")
        let startTime = ContinuousClock.now
        session.recordKeystroke(at: startTime)
        session.updateCommittedText(session.referenceText, at: startTime + .seconds(1))
        return session
    }
}
#endif
