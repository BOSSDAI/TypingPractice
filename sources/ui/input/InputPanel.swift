import SwiftUI

/// Displays pause status and restart controls alongside the platform's text editor.
struct InputPanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    #if os(macOS)
    @AppStorage("practice.disableBackspace") private var preferredBackspaceDisabled = false
    @State private var isEditorFocused = false
    #else
    @FocusState private var isEditorFocused: Bool
    #endif
    let session: PracticeSession
    let attemptID: Int
    let onLoadPassage: (String) -> Void
    let onRestartAttempt: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            HStack {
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
                    .buttonStyle(PanelActionStyle(layout: .action))
                    .fixedSize()
                    .help("重打（⌘R）")
            }
            .font(.subheadline.weight(.medium))
            editor
                .frame(minHeight: 64, maxHeight: .infinity)
            #if os(macOS)
            Toggle("禁用退格", isOn: Binding(
                get: { session.isBackspaceDisabled },
                set: { disabled in
                    guard !session.hasStarted else { return }
                    session.setBackspaceDisabled(disabled)
                    preferredBackspaceDisabled = disabled
                }
            ))
                .onChange(of: attemptID, initial: true) {
                    session.setBackspaceDisabled(preferredBackspaceDisabled)
                }
                .disabled(session.hasStarted)
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .help(session.hasStarted ? "重打或换文后可修改" : "跟打时禁止退格，也不能按 Esc 取消组字")
                .frame(maxWidth: .infinity, alignment: .trailing)
            #endif
        }
        .applyPracticePanelStyle(isFocused: isEditorFocused && !session.isCompleted)
    }

    @ViewBuilder
    private var editor: some View {
        #if os(macOS)
        TypingInputView(
            session: session, isFocused: $isEditorFocused,
            onLoad: onLoadPassage
        )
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
        .focused($isEditorFocused)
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
