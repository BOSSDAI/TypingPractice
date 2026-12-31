import SwiftUI

/// Groups the loading controls with the scrollable passage text.
struct PassagePanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @State private var showsPageTurnHint = false
    let workspace: PracticeWorkspace

    private var session: PracticeSession { workspace.session }

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            HStack {
                Label("原文", systemImage: "book")
                    .font(AppTheme.panelTitleFont)
                    .foregroundStyle(.secondary)
                PassageSourceButton(passage: session.passage)
                Spacer()
                #if os(macOS)
                Text("⌘V 从剪贴板载文")
                    .foregroundStyle(Color.secondary)
                #endif
                LoadPassageMenu(workspace: workspace)
            }
            .font(.subheadline.weight(.medium))
            PassageTextView(session: session, attemptID: workspace.attemptID)
                .onPreferenceChange(PassagePageTurnHint.self) { showsPageTurnHint = $0 }
            passageFooter
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .applyPracticePanelStyle()
    }

    private var passageFooter: some View {
        HStack(spacing: 12) {
            if session.isCompleted {
                PassageLegend(counts: PassageHighlighter.counts(in: session))
                if workspace.review != nil {
                    MistakeReviewButton {
                        workspace.passageDialog = .mistakeReview
                    }
                }
            }
            Spacer(minLength: 0)
            if session.passage.isShuffled {
                Button("恢复原序", action: workspace.restoreOriginalOrder)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .fixedSize()
                    .help("恢复最初的字序并重新开始练习")
            }
            if showsPageTurnHint && !session.isCompleted {
                Label("下一行自动翻页", systemImage: "chevron.down.2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .fixedSize()
            }
            Button(workspace.shuffleTitle, systemImage: "shuffle", action: workspace.shufflePassage)
                .buttonStyle(PanelActionStyle(layout: .action))
                .fixedSize()
                .disabled(!session.passage.canShuffle)
                .help("\(workspace.shuffleTitle)并重新开始练习")
        }
    }
}

private struct MistakeReviewButton: View {
    @State private var isHovered = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MistakeReviewLabel()
                .imageScale(.large)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 9)
                .frame(height: 26)
                .background(
                    Color.accentColor.opacity(isHovered ? 0.18 : 0.09),
                    in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.borderless)
        .fixedSize()
        .onHover { isHovered = $0 }
    }
}

#if DEBUG
#Preview("Passage Panel") {
    @Previewable @State var workspace = PracticeWorkspace { try PracticeStore(path: ":memory:") }
    PassagePanel(workspace: workspace)
        .onAppear { workspace.startSession(.makePreviewSession()) }
        .padding()
        .frame(width: 720)
}
#endif
