import SwiftUI

/// Shows the current exercise, progress, and text editor.
struct PracticeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var passageDialog: PassageDialog?
    @State private var session = PracticeSession(
        passageText: PracticeConfiguration.initialPassageText)
    /// Give the editor a new ID on each retry to clear its text and undo history.
    @State private var attemptID = 0

    var body: some View {
        #if os(macOS)
        GeometryReader { geometry in
            workspace(
                panelSpacing: AppTheme.panelSpacing(for: geometry.size.height),
                horizontalMargin: AppTheme.horizontalMargin(for: geometry.size.width),
                topMargin: AppTheme.topMargin(contentOriginY: geometry.frame(in: .global).minY))
            .environment(\.practiceWindowSize, geometry.size)
        }
        .frame(
            minWidth: WindowConfiguration.minimumSize.width,
            minHeight: WindowConfiguration.minimumSize.height)
        #else
        workspace(
            panelSpacing: AppTheme.panelSpacing, horizontalMargin: AppTheme.minimumHorizontalMargin,
            topMargin: AppTheme.topMargin)
        #endif
    }

    private func workspace(panelSpacing: CGFloat, horizontalMargin: CGFloat, topMargin: CGFloat)
        -> some View
    {
        VStack(spacing: 0) {
            // Let the outer margins contract once the panels reach their minimum heights.
            Spacer(minLength: 8)
                .frame(maxHeight: topMargin)
                .layoutPriority(1)
            StatisticsPanel(session: session)
                .padding(.bottom, panelSpacing)
            PracticePanelLayout(spacing: panelSpacing) {
                PassagePanel(session: session, attemptID: attemptID, onStartSession: startSession)
                InputPanel(
                    session: session, attemptID: attemptID,
                    onLoadPassage: loadPassage, onRestartAttempt: restartAttempt
                )
            }
            Spacer(minLength: 16)
                .frame(maxHeight: AppTheme.bottomMargin)
                .layoutPriority(1)
        }
        .environment(\.practicePanelSpacing, panelSpacing)
        .frame(maxWidth: AppTheme.maximumPanelWidth)
        .padding(.horizontal, horizontalMargin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
        .modifier(
            PassageDialogPresenter(
                selection: $passageDialog, currentPassageText: session.passage.originalText,
                onStartSession: startSession))
    }

    // MARK: - Session Control

    /// Ignores blank clipboard text so the current exercise stays open.
    ///
    /// - Parameter passageText: The clipboard text before cleaning up line breaks.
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

/// Splits the space below the statistics between the passage and the editor.
private struct PracticePanelLayout: Layout {
    let spacing: CGFloat
    private let passageShare: CGFloat = 0.45
    private let minimumHeightDifference: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let minimum = ProposedViewSize(width: proposal.width, height: 0)
        let passage = subviews[0].sizeThatFits(minimum)
        let input = subviews[1].sizeThatFits(minimum)
        // Keep the input panel slightly taller even at the smallest window size.
        let inputHeight = max(input.height, passage.height + minimumHeightDifference)
        let minimumHeight = passage.height + spacing + inputHeight
        return CGSize(
            width: max(passage.width, input.width),
            height: max(minimumHeight, proposal.height ?? 0))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let availableHeight = bounds.height - spacing
        let minimum = ProposedViewSize(width: bounds.width, height: 0)
        let minimumPassageHeight = subviews[0].sizeThatFits(minimum).height
        let passageHeight = max(minimumPassageHeight, availableHeight * passageShare)
        subviews[0].place(
            at: bounds.origin,
            proposal: ProposedViewSize(width: bounds.width, height: passageHeight))
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + passageHeight + spacing),
            proposal: ProposedViewSize(width: bounds.width, height: availableHeight - passageHeight)
        )
    }
}

#Preview("Practice Workspace") {
    PracticeView()
}
