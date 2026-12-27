import SwiftUI

/// Groups the loading controls with the scrollable passage text.
struct PassagePanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @State private var showsPageTurnHint = false
    let session: PracticeSession
    let attemptID: Int
    let onStartSession: (PracticeSession) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            HStack(alignment: .firstTextBaseline) {
                Label("原文", systemImage: "book")
                    .foregroundStyle(.secondary)
                PassageSourceButton(passage: session.passage)
                Spacer()
                #if os(macOS)
                Text("⌘V 从剪贴板载文")
                    .foregroundStyle(Color.secondary)
                #endif
                LoadPassageMenu(
                    currentPassageText: session.passage.originalText, onStartSession: onStartSession
                )
            }
            .font(.subheadline.weight(.medium))
            PassageTextView(session: session, attemptID: attemptID)
                .onPreferenceChange(PassagePageTurnHint.self) { showsPageTurnHint = $0 }
            passageFooter
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .applyPracticePanelStyle()
    }

    private var passageFooter: some View {
        HStack(spacing: 12) {
            Spacer()
            if session.passage.isShuffled {
                Button("恢复原序") {
                    onStartSession(
                        PracticeSession(passage: session.passage.restoringOriginalOrder()))
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .help("恢复最初的字序并重新开始练习")
            }
            if showsPageTurnHint {
                Label("下一行自动翻页", systemImage: "chevron.down.2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                    .fixedSize()
            }
            Button("乱序", systemImage: "shuffle") {
                onStartSession(PracticeSession(passage: session.passage.shufflingCharacters()))
            }
            .buttonStyle(PanelActionStyle(showsChevron: false))
            .fixedSize()
            .disabled(!session.passage.canShuffle)
            .help("打乱字和标点并重新开始练习")
        }
    }
}

#if DEBUG
#Preview("Passage Panel") {
    @Previewable @State var session = PracticeSession.makePreviewSession()
    PassagePanel(session: session, attemptID: 0) { session = $0 }
        .padding()
        .frame(width: 720)
}
#endif
