import SwiftUI

/// Keeps the current exercise mounted while the user browses the mistake book.
struct PracticeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var workspace = PracticeWorkspace()
    @State private var isSidebarExpanded = true

    var body: some View {
        #if os(macOS)
        GeometryReader { geometry in
            let sidebarWidth = PracticeSidebar.width(
                isExpanded: isSidebarExpanded, windowWidth: geometry.size.width)
            let contentWidth = geometry.size.width - sidebarWidth
            let topMargin = AppTheme.topMargin(contentOriginY: geometry.frame(in: .global).minY)
            let showsPractice = workspace.section == .practice

            HStack(spacing: 0) {
                PracticeSidebar(
                    workspace: workspace, isExpanded: $isSidebarExpanded, topMargin: topMargin
                )
                .frame(width: sidebarWidth)

                ZStack {
                    panels(
                        panelSpacing: AppTheme.panelSpacing(for: geometry.size.height),
                        horizontalMargin: AppTheme.horizontalMargin(for: contentWidth),
                        topMargin: topMargin,
                        compactMetrics: contentWidth < WindowConfiguration.minimumSize.width
                    )
                    .opacity(showsPractice ? 1 : 0)
                    .disabled(!showsPractice)
                    .allowsHitTesting(showsPractice)
                    .accessibilityHidden(!showsPractice)

                    if !showsPractice {
                        ContentUnavailableView {
                            Label("暂无错题", systemImage: "text.book.closed")
                        } actions: {
                            #if DEBUG
                            Button("试用整理错题…") {
                                workspace.passageDialog = .mistakeReviewExample
                            }
                            #endif
                        }
                    }
                }
            }
            .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
            .modifier(dialogPresenter)
            .environment(\.practiceWindowSize, geometry.size)
        }
        .frame(
            minWidth: WindowConfiguration.minimumSize.width,
            minHeight: WindowConfiguration.minimumSize.height
        )
        .environment(\.practiceFont, AppTheme.practiceFont(sizeStep: workspace.textSizeStep))
        .focusedSceneValue(
            workspace.section == .practice && workspace.passageDialog == nil ? workspace : nil)
        #else
        panels(
            panelSpacing: AppTheme.panelSpacing, horizontalMargin: AppTheme.minimumHorizontalMargin,
            topMargin: AppTheme.topMargin
        )
        .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
        .modifier(dialogPresenter)
        #endif
    }

    private var dialogPresenter: PassageDialogPresenter {
        PassageDialogPresenter(
            selection: $workspace.passageDialog,
            session: workspace.session,
            onStartSession: workspace.startSession)
    }

    private func panels(
        panelSpacing: CGFloat, horizontalMargin: CGFloat, topMargin: CGFloat,
        compactMetrics: Bool = false
    ) -> some View {
        VStack(spacing: 0) {
            // Let the outer margins contract once the panels reach their minimum heights.
            Spacer(minLength: 8)
                .frame(maxHeight: topMargin)
                .layoutPriority(1)
            StatisticsPanel(session: workspace.session, compactMetrics: compactMetrics)
                .padding(.bottom, panelSpacing)
            PracticePanelLayout(spacing: panelSpacing) {
                PassagePanel(workspace: workspace)
                InputPanel(
                    session: workspace.session, attemptID: workspace.attemptID,
                    onLoadPassage: workspace.loadPassage, onRestartAttempt: workspace.restartAttempt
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
