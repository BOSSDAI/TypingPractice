import SwiftUI

/// Owns one practice session and shows its progress alongside the editor.
struct ContentView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var session = PracticeSession(passage: "清晨，阳光穿过树叶，落在窗前的书页上。")
    /// Changing the editor's identity on retry clears AppKit's text and undo history.
    @State private var attempt = 0
    @State private var showsPassageEditor = false
    @State private var showsPassageOptions = false
    @State private var isPassageEditorHovered = false
    @State private var referencePosition = ScrollPosition(edge: .top)
    @State private var visibleReference = CGRect.zero
    @State private var referenceOverflows = false
    private let referenceHeight: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.panelSpacing) {
            StatisticsPanel(session: session)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("原文", systemImage: "book")
                        .foregroundStyle(.secondary)
                    Spacer()
                    #if os(macOS)
                    Text("⌘V 从剪贴板载文")
                        .foregroundStyle(Color.secondary)
                    #endif
                    Button {
                        showsPassageOptions.toggle()
                    } label: {
                        Label("载文", systemImage: "doc.badge.plus")
                    }
                    .buttonStyle(PanelActionStyle())
                    .fixedSize()
                    .popover(isPresented: $showsPassageOptions, arrowEdge: .bottom) {
                        Button {
                            showsPassageOptions = false
                            showsPassageEditor = true
                        } label: {
                            Label {
                                Text("打开写字板")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Color.primary)
                            } icon: {
                                Image(systemName: "square.and.pencil")
                                    .foregroundStyle(Color.accentColor)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                .primary.opacity(isPassageEditorHovered ? 0.13 : 0),
                                in: RoundedRectangle(cornerRadius: 7)
                            )
                            .contentShape(Rectangle())
                            .onHover { isPassageEditorHovered = $0 }
                        }
                        .buttonStyle(.plain)
                        .padding(5)
                        .onDisappear { isPassageEditorHovered = false }
                    }
                }
                .font(.subheadline.weight(.medium))
                ScrollView(.vertical) {
                    referenceText
                        .font(.title)
                        .lineSpacing(8)
                        .textRenderer(PassageRenderer())
                        .textSelection(.enabled)
                        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                            if let layout = layouts.first {
                                GeometryReader { geometry in
                                    let target = referenceTarget(layout, in: geometry)
                                    Color.clear
                                        .onChange(of: target, initial: true) {
                                            reveal(target.line)
                                        }
                                }
                                .allowsHitTesting(false)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.bottom, 8)
                        .padding(.horizontal, 4)
                }
                .scrollPosition($referencePosition)
                .scrollDisabled(!referenceOverflows)
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .onScrollGeometryChange(for: Bool.self) {
                    $0.contentSize.height > $0.containerSize.height
                } action: { _, overflows in
                    referenceOverflows = overflows
                    if !overflows { referencePosition.scrollTo(edge: .top) }
                }
                .onScrollGeometryChange(for: CGRect.self) {
                    $0.visibleRect
                } action: { _, rect in
                    visibleReference = rect
                }
                .frame(height: referenceHeight)
                .padding(.horizontal, -4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .practicePanel()

            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Label("输入区", systemImage: "keyboard")
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    #if os(macOS)
                    if session.isPaused {
                        Label("已暂停，输入文字或按回车继续", systemImage: "pause.circle")
                            .foregroundStyle(Color.accentColor)
                    } else if !session.isComplete {
                        Text("回车暂停")
                            .foregroundStyle(Color.secondary)
                    }
                    #endif
                    Button("重打", systemImage: "arrow.counterclockwise") {
                        session.retry()
                        attempt += 1
                    }
                    .buttonStyle(PanelActionStyle(showsChevron: false))
                    .fixedSize()
                }
                .font(.subheadline.weight(.medium))
                #if os(macOS)
                TypingInputView(session: session, onLoad: loadPassage)
                    .id(attempt)
                #else
                TextEditor(
                    text: Binding(
                        get: { session.input },
                        set: { session.update(committedText: $0) }
                    )
                )
                .font(.title)
                .scrollContentBackground(.hidden)
                .disabled(session.isComplete)
                #endif
            }
            .frame(minHeight: 64, alignment: .topLeading)
            .practicePanel(isInput: true)
        }
        .padding(.horizontal, AppTheme.horizontalMargin)
        .padding(.top, AppTheme.topMargin)
        .padding(.bottom, AppTheme.bottomMargin)
        .frame(maxWidth: AppTheme.maximumWidth, maxHeight: AppTheme.maximumHeight)
        .containerRelativeFrame(.vertical, alignment: .top) { height, _ in
            // Center this container so 40% of the extra height sits above the workspace.
            height - max(0, height - AppTheme.maximumHeight) * 0.8
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.canvas(for: colorScheme).ignoresSafeArea())
        .sheet(isPresented: $showsPassageEditor) {
            PassageEditor(onLoad: loadPassage)
        }
    }

    private func loadPassage(_ text: String) {
        guard !text.allSatisfy(\.isWhitespace) else { return }
        session = PracticeSession(passage: text)
        attempt += 1
        referencePosition.scrollTo(edge: .top)
    }

    /// Track edits independently of scrolling so the reader can browse between keystrokes.
    private struct ReferenceTarget: Equatable {
        let line: CGRect
        let cursor: Int
        let attempt: Int
        let width: CGFloat
    }

    private func referenceTarget(
        _ text: Text.LayoutKey.AnchoredLayout, in geometry: GeometryProxy
    ) -> ReferenceTarget {
        let line =
            text.layout.first { line in
                line.contains { $0[CursorTarget.self] != nil }
            } ?? text.layout.last
        let bounds = line?.typographicBounds.rect ?? .zero
        let rect = bounds.offsetBy(dx: 0, dy: geometry[text.origin].y)
        return ReferenceTarget(
            line: rect, cursor: session.cursor, attempt: attempt, width: geometry.size.width)
    }

    private func reveal(_ line: CGRect) {
        // Leave enough space below the baseline for the triangular pointer.
        if line.minY < visibleReference.minY {
            referencePosition.scrollTo(y: max(0, line.minY))
        } else if line.maxY + 8 > visibleReference.maxY {
            let lookAhead = min(line.height + 8, max(0, referenceHeight - line.height - 8))
            referencePosition.scrollTo(y: max(0, line.maxY + 8 + lookAhead - referenceHeight))
        }
    }

    /// The scored passage with a cursor target only while the attempt is active.
    private var referenceText: Text {
        var result = AttributedString(session.passage)
        let matches = session.matches
        let cursor = session.cursor
        var index = result.startIndex
        let opacity = colorScheme == .dark ? 0.36 : 0.26
        let corrected = Color.indigo.opacity(colorScheme == .dark ? 0.43 : 0.26)
        for (offset, match) in matches.enumerated() {
            let end = result.characters.index(after: index)
            let correctColor =
                session.mistakePositions.contains(offset)
                ? corrected : Color.green.opacity(opacity)
            result[index..<end].backgroundColor = match ? correctColor : Color.red.opacity(opacity)
            index = end
        }
        guard !session.isComplete else { return Text(result) }
        let split = result.characters.index(result.startIndex, offsetBy: cursor)
        let prefix = Text(AttributedString(result[..<split]))
        let suffix = Text(AttributedString(result[split...])).customAttribute(CursorTarget())
        return Text("\(prefix)\(suffix)")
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
