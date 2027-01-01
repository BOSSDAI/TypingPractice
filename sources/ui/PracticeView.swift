import SwiftUI

/// Keeps the current exercise mounted while the user browses other sections.
struct PracticeView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var workspace: PracticeWorkspace
    @AppStorage("practice.pairedLines") private var pairedLines = false
    @State private var isSidebarExpanded = true

    init(workspace: PracticeWorkspace) {
        _workspace = State(initialValue: workspace)
    }

    init() {
        self.init(workspace: PracticeWorkspace())
    }

    var body: some View {
        #if os(macOS)
        GeometryReader { geometry in
            let sidebarWidth = PracticeSidebar.width(
                isExpanded: isSidebarExpanded, windowWidth: geometry.size.width)
            let contentWidth = geometry.size.width - sidebarWidth
            let topMargin = AppTheme.topMargin(contentOriginY: geometry.frame(in: .global).minY)

            HStack(spacing: 0) {
                PracticeSidebar(
                    workspace: workspace, isExpanded: $isSidebarExpanded, topMargin: topMargin
                )
                .frame(width: sidebarWidth)

                panels(
                    panelSpacing: AppTheme.panelSpacing(for: geometry.size.height),
                    horizontalMargin: AppTheme.horizontalMargin(for: contentWidth),
                    topMargin: topMargin,
                    compact: contentWidth < WindowConfiguration.minimumSize.width
                )
            }
            .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
            .modifier(PassageDialogPresenter(workspace: workspace))
            .environment(\.practiceWindowSize, geometry.size)
        }
        .frame(
            minWidth: WindowConfiguration.minimumSize.width,
            minHeight: WindowConfiguration.minimumSize.height
        )
        .onAppear { workspace.mistakeBook.load() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            if workspace.section != .history { workspace.expireHistoryDetails() }
        }
        .alert(
            workspace.needsScoreRetry ? "练习结果未保存" : "错题本",
            isPresented: Binding(
                get: { workspace.mistakeBook.failure != nil },
                set: { if !$0 { workspace.mistakeBook.failure = nil } })
        ) {
            if workspace.needsScoreRetry {
                Button("重试") { workspace.saveAttempt() }
            }
            Button("好", role: .cancel) {}
        } message: {
            Text(workspace.mistakeBook.failure ?? "")
        }
        .environment(\.practiceFont, AppTheme.practiceFont(sizeStep: workspace.textSizeStep))
        .focusedSceneValue(
            workspace.section == .practice && workspace.passageDialog == nil ? workspace : nil)
        #else
        panels(
            panelSpacing: AppTheme.panelSpacing, horizontalMargin: AppTheme.minimumHorizontalMargin,
            topMargin: AppTheme.topMargin
        )
        .background(AppTheme.resolveCanvasColor(for: colorScheme).ignoresSafeArea())
        .modifier(PassageDialogPresenter(workspace: workspace))
        #endif
    }

    private func panels(
        panelSpacing: CGFloat, horizontalMargin: CGFloat, topMargin: CGFloat,
        compact: Bool = false
    ) -> some View {
        let showsPractice = workspace.section == .practice
        return VStack(spacing: 0) {
            // Let the outer margins contract once the panels reach their minimum heights.
            Spacer(minLength: 8)
                .frame(maxHeight: topMargin)
                .layoutPriority(1)
            ZStack {
                practicePanels(spacing: panelSpacing, compactMetrics: compact)
                    .opacity(showsPractice ? 1 : 0)
                    .disabled(!showsPractice)
                    .allowsHitTesting(showsPractice)
                    .accessibilityHidden(!showsPractice)

                #if os(macOS)
                if workspace.section == .mistakeBook {
                    MistakeBookView(
                        model: workspace.mistakeBook, compact: compact,
                        onPractice: workspace.practiceSelectedTerms)
                } else if workspace.section == .personalArticles {
                    PersonalArticlesView(library: workspace.personalLibrary, onPractice: workspace.practiceArticle)
                } else if workspace.section == .history {
                    HistoryView(workspace: workspace, compact: compact)
                }
                #endif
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

    private func practicePanels(spacing: CGFloat, compactMetrics: Bool) -> some View {
        VStack(spacing: spacing) {
            StatisticsPanel(session: workspace.session, compactMetrics: compactMetrics)
            PracticePanelLayout(spacing: spacing) {
                if !pairedLines {
                    PassagePanel(workspace: workspace, pairedLines: $pairedLines)
                }
                InputPanel(workspace: workspace, pairedLines: $pairedLines)
            }
        }
    }
}

/// Splits the space below the statistics between the passage and the editor.
private struct PracticePanelLayout: Layout {
    let spacing: CGFloat
    private let passageShare: CGFloat = 0.45
    private let minimumHeightDifference: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if subviews.count == 1 {
            return subviews[0].sizeThatFits(proposal)
        }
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
        if subviews.count == 1 {
            subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
            return
        }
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
    PracticeView(workspace: PracticeWorkspace { try PracticeStore(path: ":memory:") })
}
