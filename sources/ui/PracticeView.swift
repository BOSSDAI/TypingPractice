import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct PracticeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var session = PracticeSession(
        referenceText: PracticeConfiguration.initialPassage)
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attemptID = 0

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.panelSpacing) {
            StatisticsPanel(session: session)
            ReferencePanel(session: session, attemptID: attemptID, onLoadPassage: loadPassage)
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

    private func loadPassage(_ passageText: String) {
        guard !passageText.allSatisfy(\.isWhitespace) else {
            return
        }
        session = PracticeSession(referenceText: passageText)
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
