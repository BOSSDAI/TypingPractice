import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct ContentView: View {
    @State private var session = PracticeSession(passage: "清晨，阳光穿过树叶，落在窗前的书页上。")
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(session.isComplete ? "跟打完成" : "跟打练习")
                    .font(.headline)
                Spacer()
                if let accuracy = session.accuracy {
                    Text("准确率 \(accuracy, format: .percent.precision(.fractionLength(1)))")
                        .monospacedDigit()
                }
            }
            ProgressView(value: Double(min(session.input.count, session.passage.count)),
                         total: Double(session.passage.count))
                .accessibilityLabel("跟打进度")
            VStack(alignment: .leading, spacing: 10) {
                Label("原文", systemImage: "book")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(verbatim: session.passage)
                    .font(.title2)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 10) {
                Label("输入区", systemImage: "keyboard")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.accentColor)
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
            .padding(16)
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.accentColor.opacity(0.4))
                    .allowsHitTesting(false)
            }
        }
        .padding()
        .navigationTitle("五笔跟打器")
        .toolbar {
            Button("重打", systemImage: "arrow.counterclockwise") {
                session.retry()
                attempt += 1
            }
        }
    }
}

#Preview {
    ContentView()
}
