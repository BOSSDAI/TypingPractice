import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct ContentView: View {
    @State private var session = PracticeSession(passage: "清晨，阳光穿过树叶，落在窗前的书页上。")
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(session.isComplete ? "Complete" : "Typing Practice")
                    .font(.headline)
                Spacer()
                if let accuracy = session.accuracy {
                    Text("Accuracy \(accuracy, format: .percent.precision(.fractionLength(1)))")
                        .monospacedDigit()
                }
            }
            ProgressView(value: Double(min(session.input.count, session.passage.count)),
                         total: Double(session.passage.count))
                .accessibilityLabel("Passage progress")
            Text(verbatim: session.passage)
                .font(.title2)
                .textSelection(.enabled)
            Divider()
            #if os(macOS)
            TypingInputView(session: session)
                .id(attempt)
            #else
            TextEditor(text: Binding(
                get: { session.input },
                set: { session.update(committedText: $0) }
            ))
            .disabled(session.isComplete)
            #endif
        }
        .padding()
        .toolbar {
            Button("Retry", systemImage: "arrow.counterclockwise") {
                session.retry()
                attempt += 1
            }
        }
    }
}

#Preview {
    ContentView()
}
