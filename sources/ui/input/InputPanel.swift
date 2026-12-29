import SwiftUI

/// Displays pause status and restart controls alongside the platform's text editor.
struct InputPanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    @Environment(\.appearsActive) private var appearsActive
    @FocusState private var isEditorFocused: Bool
    let session: PracticeSession
    let attemptID: Int
    let onLoadPassage: (String) -> Void
    let onRestartAttempt: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            HStack(alignment: .firstTextBaseline) {
                Label("输入", systemImage: "keyboard")
                    .font(AppTheme.panelTitleFont)
                    .foregroundStyle(Color.accentColor)
                Spacer()
                #if os(macOS)
                if session.isPaused {
                    Label("已暂停，输入文字或按 Shift + 回车继续", systemImage: "pause.circle")
                        .foregroundStyle(Color.accentColor)
                } else if !session.isCompleted {
                    Text("Shift + 回车暂停")
                        .foregroundStyle(Color.secondary)
                }
                #endif
                Button("重打", systemImage: "arrow.counterclockwise", action: onRestartAttempt)
                    .buttonStyle(PanelActionStyle(showsChevron: false))
                    .fixedSize()
            }
            .font(.subheadline.weight(.medium))
            editor
                .focused($isEditorFocused)
                .frame(minHeight: 64, maxHeight: .infinity)
        }
        .applyPracticePanelStyle(isFocused: appearsActive && isEditorFocused && !session.isCompleted)
    }

    @ViewBuilder
    private var editor: some View {
        #if os(macOS)
        TypingInputView(session: session, onLoad: onLoadPassage)
            .id(attemptID)
        #else
        TextEditor(
            text: Binding(
                get: {
                    session.committedText
                },
                set: {
                    session.updateCommittedText($0)
                }
            )
        )
        .font(.title)
        .scrollContentBackground(.hidden)
        .disabled(session.isCompleted)
        #endif
    }
}

#Preview("Input Panel") {
    @Previewable @State var session = PracticeSession(
        passageText: PracticeConfiguration.initialPassageText)
    @Previewable @State var attemptID = 0
    InputPanel(
        session: session, attemptID: attemptID,
        onLoadPassage: { passageText in
            session = PracticeSession(passageText: passageText)
            attemptID += 1
        },
        onRestartAttempt: {
            session.restartAttempt()
            attemptID += 1
        }
    )
    .padding()
    .frame(width: 720, height: 200)
}
