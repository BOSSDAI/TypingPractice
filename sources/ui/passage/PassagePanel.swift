import SwiftUI

/// Groups the loading controls with the scrollable passage text.
struct PassagePanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @State private var showsPageTurnHint = false
    let workspace: PracticeWorkspace
    @Binding var pairedLines: Bool

    private var session: PracticeSession { workspace.session }

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            PassageHeader(workspace: workspace, pairedLines: $pairedLines)
            PassageTextView(session: session, attemptID: workspace.attemptID)
                .onPreferenceChange(PassagePageTurnHint.self) { showsPageTurnHint = $0 }
            PassageFooter(workspace: workspace, showsPageTurnHint: showsPageTurnHint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .applyPracticePanelStyle()
    }
}

struct PassageHeader: View {
    let workspace: PracticeWorkspace
    @Binding var pairedLines: Bool

    var body: some View {
        HStack(spacing: 10) {
            Label(pairedLines ? "跟打" : "原文", systemImage: pairedLines ? "keyboard" : "book")
                .font(AppTheme.panelTitleFont)
                .foregroundStyle(.secondary)
                .fixedSize()
            PassageSourceButton(passage: workspace.session.passage)
            Spacer(minLength: 0)
            #if os(macOS)
            if !pairedLines && workspace.session.passage.metadata == nil {
                ViewThatFits {
                    Text("⌘V 从剪贴板载文").foregroundStyle(.secondary).fixedSize()
                    Color.clear.frame(width: 0, height: 0)
                }
            }
            if pairedLines {
                Button(
                    "重打", systemImage: "arrow.counterclockwise", action: workspace.restartAttempt
                )
                .buttonStyle(PanelActionStyle(layout: .action))
                .fixedSize()
                .help("重打（⌘R）")
            }
            Picker("跟打布局", selection: $pairedLines) {
                Text("分区").tag(false)
                Text("逐行").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("分区显示原文和输入，或在每行原文下方跟打")
            #endif
            LoadPassageMenu(workspace: workspace)
        }
        .font(.subheadline.weight(.medium))
    }
}

struct PassageFooter: View {
    let workspace: PracticeWorkspace
    let showsPageTurnHint: Bool
    var pairedLines = false
    private var session: PracticeSession { workspace.session }

    var body: some View {
        HStack(spacing: 12) {
            if pairedLines && !session.isCompleted {
                Text(session.isPaused ? "已暂停，输入继续" : "Shift + 回车暂停")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(session.isPaused ? Color.accentColor : .secondary)
                    .lineLimit(1)
            }
            if session.isCompleted {
                PassageLegend(counts: PassageHighlighter.counts(in: session))
                if workspace.review != nil {
                    MistakeReviewButton {
                        workspace.passageDialog = .mistakeReview
                    }
                }
            }
            Spacer(minLength: 0)
            #if os(macOS)
            if pairedLines && !session.isCompleted {
                BackspaceToggle(session: session, attemptID: workspace.attemptID)
            }
            #endif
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
    PassagePanel(workspace: workspace, pairedLines: .constant(false))
        .onAppear { workspace.startSession(.makePreviewSession()) }
        .padding()
        .frame(width: 720)
}
#endif
