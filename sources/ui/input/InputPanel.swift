import SwiftUI

/// Displays pause status and restart controls alongside the platform's text editor.
struct InputPanel: View {
    let session: PracticeSession
    let attemptID: Int
    let onLoadPassage: (String) -> Void
    let onRestartAttempt: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("输入区", systemImage: "keyboard")
                    .foregroundStyle(Color.accentColor)
                Spacer()
                #if os(macOS)
                if session.isPaused {
                    Label("已暂停，输入文字或按 Shift + 空格继续", systemImage: "pause.circle")
                        .foregroundStyle(Color.accentColor)
                } else if !session.isCompleted {
                    Text("Shift + 空格暂停")
                        .foregroundStyle(Color.secondary)
                }
                #endif
                Button("重打", systemImage: "arrow.counterclockwise", action: onRestartAttempt)
                    .buttonStyle(PanelActionStyle(showsChevron: false))
                    .fixedSize()
            }
            .font(.subheadline.weight(.medium))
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
        .frame(minHeight: 64, alignment: .topLeading)
        .applyPracticePanelStyle(isInput: true)
    }
}

#Preview("Input Panel") {
    @Previewable @State var session = PracticeSession(
        referenceText: PracticeConfiguration.initialPassage)
    @Previewable @State var attemptID = 0
    InputPanel(
        session: session, attemptID: attemptID,
        onLoadPassage: { passageText in
            session = PracticeSession(referenceText: passageText)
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
