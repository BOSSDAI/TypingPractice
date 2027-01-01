import SwiftUI

/// Displays pause status and restart controls alongside the platform's text editor.
struct InputPanel: View {
    @Environment(\.practicePanelSpacing) private var panelSpacing
    #if os(macOS)
    @State private var showsHint = false
    @State private var isEditorFocused = false
    #else
    @FocusState private var isEditorFocused: Bool
    #endif
    let workspace: PracticeWorkspace
    @Binding var pairedLines: Bool
    private var session: PracticeSession { workspace.session }
    private var attemptID: Int { workspace.attemptID }

    var body: some View {
        VStack(alignment: .leading, spacing: min(10, panelSpacing)) {
            if pairedLines {
                PassageHeader(workspace: workspace, pairedLines: $pairedLines)
            } else {
                inputHeader
            }
            editor
                .frame(minHeight: 64, maxHeight: .infinity)
            #if os(macOS)
            if pairedLines {
                if session.isCompleted, !session.extraInput.isEmpty {
                    extraInputNotice(session.extraInput)
                }
                PassageFooter(workspace: workspace, showsPageTurnHint: showsHint, pairedLines: true)
            } else {
                BackspaceToggle(session: session, attemptID: attemptID)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            #endif
        }
        .applyPracticePanelStyle(isFocused: isEditorFocused && !session.isCompleted)
    }

    /// The paired editor has exactly one slot per passage character, even on a full last line.
    private func extraInputNotice(_ extra: Substring) -> some View {
        let text = String(extra.map { $0.isNewline ? "↩" : $0 })
        return HStack(spacing: 8) {
            Text("多输入 \(extra.count) 字")
                .foregroundStyle(.red)
                .fontWeight(.medium)
                .fixedSize()
            Text(verbatim: text)
                .lineLimit(1)
                .help(text)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private var inputHeader: some View {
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
            Button("重打", systemImage: "arrow.counterclockwise", action: workspace.restartAttempt)
                .buttonStyle(PanelActionStyle(layout: .action))
                .fixedSize()
                .help("重打（⌘R）")
        }
        .font(.subheadline.weight(.medium))
    }

    @ViewBuilder
    private var editor: some View {
        #if os(macOS)
        TypingInputView(
            session: session, isFocused: $isEditorFocused,
            pairedLines: pairedLines, showsHint: $showsHint, onLoad: workspace.loadPassage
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

#if os(macOS)
struct BackspaceToggle: View {
    @AppStorage("practice.disableBackspace") private var preferredBackspaceDisabled = false
    let session: PracticeSession
    let attemptID: Int

    var body: some View {
        Toggle(
            "禁用退格",
            isOn: Binding(
                get: { session.isBackspaceDisabled },
                set: { disabled in
                    guard !session.hasStarted else { return }
                    session.setBackspaceDisabled(disabled)
                    preferredBackspaceDisabled = disabled
                }
            )
        )
        .onChange(of: attemptID, initial: true) {
            session.setBackspaceDisabled(preferredBackspaceDisabled)
        }
        .disabled(session.hasStarted)
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.subheadline.weight(.medium))
        .foregroundStyle(.secondary)
        .help(session.hasStarted ? "重打或换文后可修改" : "跟打时禁止退格，也不能按 Esc 取消组字")
        .fixedSize()
    }
}
#endif

#if DEBUG
#Preview("Input Panel") {
    @Previewable @State var workspace = PracticeWorkspace { try PracticeStore(path: ":memory:") }
    InputPanel(workspace: workspace, pairedLines: .constant(false))
        .padding()
        .frame(width: 720, height: 200)
}
#endif
