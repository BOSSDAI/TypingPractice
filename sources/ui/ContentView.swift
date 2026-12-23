import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct ContentView: View {
    @State private var session = PracticeSession(passage: "清晨，阳光穿过树叶，落在窗前的书页上。")
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attempt = 0
    @State private var showsPassageEditor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StatisticsPanel(session: session)
            PassageProgress(completed: session.matches.count, total: session.passage.count)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("原文", systemImage: "book")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Menu("载文") {
                        Button("打开写字板…", systemImage: "square.and.pencil") {
                            showsPassageEditor = true
                        }
                    }
                    .fixedSize()
                }
                referenceText
                    .font(.title2)
                    .lineSpacing(8)
                    .textRenderer(PassageRenderer())
                    .padding(.bottom, 7)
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
                TextEditor(
                    text: Binding(
                        get: { session.input },
                        set: { session.update(committedText: $0) }
                    )
                )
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
        .frame(maxWidth: 900)
        .frame(maxWidth: .infinity, alignment: .center)
        .navigationTitle("五笔跟打器")
        .sheet(isPresented: $showsPassageEditor) {
            PassageEditor { passage in
                session = PracticeSession(passage: passage)
                attempt += 1
            }
        }
        .toolbar {
            Button("重打", systemImage: "arrow.counterclockwise") {
                session.retry()
                attempt += 1
            }
        }
    }

    /// The scored passage with a cursor target only while the attempt is active.
    private var referenceText: Text {
        var result = AttributedString(session.passage)
        let matches = session.matches
        let cursor = session.cursor
        var index = result.startIndex
        for (offset, match) in matches.enumerated() {
            let end = result.characters.index(after: index)
            let correctColor: Color = session.mistakePositions.contains(offset) ? .orange : .green
            result[index..<end].foregroundColor = match ? correctColor : .red
            index = end
        }
        guard !session.isComplete else { return Text(result) }
        let split = result.characters.index(result.startIndex, offsetBy: cursor)
        let prefix = Text(AttributedString(result[..<split]))
        let suffix = Text(AttributedString(result[split...])).customAttribute(CursorTarget())
        return Text("\(prefix)\(suffix)")
    }
}

/// Counts reached positions, including errors, independently of typing accuracy.
private struct PassageProgress: View {
    let completed: Int
    let total: Int

    var body: some View {
        let fraction = total > 0 ? Double(completed) / Double(total) : 0
        let percent = fraction.formatted(
            .percent.precision(.fractionLength(0...1)).rounded(rule: .down))
        let counts = Text("已打 \(completed) / \(total) 字")
        let summary = HStack(spacing: 12) {
            Text("剩余 \(total - completed) 字")
                .foregroundStyle(.secondary)
            Text(verbatim: percent)
                .fontWeight(.semibold)
                .foregroundStyle(Color.accentColor)
        }

        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    counts
                    Spacer(minLength: 16)
                    summary
                }
                VStack(alignment: .leading, spacing: 4) {
                    counts
                    summary
                }
            }
            .font(.subheadline)
            .monospacedDigit()
            ProgressView(value: fraction)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Marks the suffix starting at the caret without inserting a character into the passage.
private struct CursorTarget: TextAttribute {}

/// Draws a pointer below the caret without changing character spacing.
private struct PassageRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var marked = false
        for line in layout {
            context.draw(line)
            // Use the first marked run so the pointer follows wrapping without taking up space.
            guard !marked, let run = line.first(where: { $0[CursorTarget.self] != nil }) else {
                continue
            }
            let x = run.typographicBounds.rect.minX
            let y = line.typographicBounds.rect.maxY
            var pointer = Path()
            pointer.move(to: CGPoint(x: x, y: y))
            pointer.addLine(to: CGPoint(x: x - 4, y: y + 6))
            pointer.addLine(to: CGPoint(x: x + 4, y: y + 6))
            pointer.closeSubpath()
            context.fill(pointer, with: .color(.blue))
            marked = true
        }
    }
}

#Preview {
    ContentView()
}
