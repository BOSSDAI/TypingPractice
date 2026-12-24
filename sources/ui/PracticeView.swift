import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct PracticeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var session = PracticeSession(
        passageText: PracticeConfiguration.initialPassageText)
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attemptID = 0

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.panelSpacing) {
            StatisticsPanel(session: session)
            PassagePanel(session: session, attemptID: attemptID, onStartSession: startSession)
            InputPanel(
                session: session, attemptID: attemptID,
                onLoadPassage: loadPassage, onRestartAttempt: restartAttempt
            )
        }
        .padding(.horizontal, AppTheme.horizontalMargin)
        .padding(.top, AppTheme.topMargin)
        .padding(.bottom, AppTheme.bottomMargin)
        .frame(maxWidth: AppTheme.maximumWidth, maxHeight: AppTheme.maximumHeight)
        .containerRelativeFrame(.vertical, alignment: .top) { containerHeight, _ in
            AppTheme.calculateWorkspaceContainerHeight(for: containerHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
    }

    // MARK: - Session Control

    /// Ignores blank clipboard text so an empty paste preserves the current attempt.
    ///
    /// - Parameter passageText: The clipboard contents before normalization.
    private func loadPassage(_ passageText: String) {
        guard !passageText.allSatisfy(\.isWhitespace) else {
            return
        }
        startSession(PracticeSession(passageText: passageText))
    }

    /// Replaces the session and resets the editor's text, undo history, and scroll position.
    ///
    /// - Parameter newSession: The session prepared for the newly loaded passage.
    private func startSession(_ newSession: PracticeSession) {
        session = newSession
        attemptID += 1
    }

    private func restartAttempt() {
        session.restartAttempt()
        attemptID += 1
    }
}

#Preview("Practice Workspace") {
    PracticeView()
}
