import SwiftUI

/// Highlights committed characters and keeps the next character visible during typing.
struct PassageTextView: View {
    let session: PracticeSession
    let attemptID: Int
    private static let passagePanelHeight: CGFloat = 120

    @Environment(\.colorScheme) private var colorScheme
    @State private var passageScrollPosition = ScrollPosition(edge: .top)
    @State private var visiblePassageRect = CGRect.zero
    @State private var isPassageScrollable = false

    var body: some View {
        ScrollView(.vertical) {
            highlightedPassageText
                .font(.title)
                .lineSpacing(8)
                .textRenderer(PassageRenderer())
                .textSelection(.enabled)
                .overlayPreferenceValue(Text.LayoutKey.self) { textLayouts in
                    if let textLayout = textLayouts.first {
                        GeometryReader { scrollGeometry in
                            let cursorTarget = findPassageTarget(textLayout, in: scrollGeometry)
                            Color.clear
                                .onChange(of: cursorTarget, initial: true) {
                                    reveal(cursorTarget.cursorLineFrame)
                                }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 8)
                .padding(.horizontal, 4)
        }
        .scrollPosition($passageScrollPosition)
        .onChange(of: ObjectIdentifier(session)) {
            // Loading starts a new session even if the text is the same.
            passageScrollPosition.scrollTo(edge: .top)
        }
        .scrollDisabled(!isPassageScrollable)
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentSize.height > $0.containerSize.height
        } action: { _, isScrollable in
            isPassageScrollable = isScrollable
            if !isScrollable {
                passageScrollPosition.scrollTo(edge: .top)
            }
        }
        .onScrollGeometryChange(for: CGRect.self) {
            $0.visibleRect
        } action: { _, visibleRect in
            visiblePassageRect = visibleRect
        }
        .frame(height: Self.passagePanelHeight)
        .padding(.horizontal, -4)
    }

    /// Shows which characters match and hides the cursor when practice ends.
    private var highlightedPassageText: Text {
        var attributedPassageText = AttributedString(session.passage.text)
        var characterStartIndex = attributedPassageText.startIndex
        let highlightOpacity = colorScheme == .dark ? 0.36 : 0.26
        let afterCorrectionBackground = Color.indigo.opacity(colorScheme == .dark ? 0.43 : 0.26)
        for (characterPosition, isCorrect) in session.currentCorrectnessByPosition.enumerated() {
            let characterEndIndex = attributedPassageText.characters.index(
                after: characterStartIndex)
            let matchingCharacterBackground =
                session.positionsEverIncorrect.contains(characterPosition)
                ? afterCorrectionBackground : Color.green.opacity(highlightOpacity)
            attributedPassageText[characterStartIndex..<characterEndIndex].backgroundColor =
                isCorrect ? matchingCharacterBackground : Color.red.opacity(highlightOpacity)
            characterStartIndex = characterEndIndex
        }
        guard !session.isCompleted else {
            return Text(attributedPassageText)
        }
        let cursorIndex = attributedPassageText.characters.index(
            attributedPassageText.startIndex, offsetBy: session.cursorPosition)
        // A line break is invisible. Put the pointer just after the previous character.
        let isLineBreak = attributedPassageText.characters[cursorIndex...].first?.isNewline == true
        let targetIndex =
            isLineBreak ? attributedPassageText.characters.index(before: cursorIndex) : cursorIndex
        let beforeTarget = Text(AttributedString(attributedPassageText[..<targetIndex]))
        let fromTarget = Text(AttributedString(attributedPassageText[targetIndex...]))
            .customAttribute(CursorTarget(isLineBreak: isLineBreak))
        return Text("\(beforeTarget)\(fromTarget)")
    }

    // MARK: - Passage Scrolling

    /// Track edits separately so the user can scroll between keystrokes.
    private struct PassageTarget: Equatable {
        let cursorLineFrame: CGRect
        let cursorPosition: Int
        let attemptID: Int
        let viewportWidth: CGFloat
    }

    private func findPassageTarget(
        _ anchoredLayout: Text.LayoutKey.AnchoredLayout, in scrollGeometry: GeometryProxy
    ) -> PassageTarget {
        let cursorLine =
            anchoredLayout.layout.first { line in
                line.contains {
                    $0[CursorTarget.self] != nil
                }
            } ?? anchoredLayout.layout.last
        let localLineBounds = cursorLine?.typographicBounds.rect ?? .zero
        let lineFrameInScrollView = localLineBounds.offsetBy(
            dx: 0, dy: scrollGeometry[anchoredLayout.origin].y)
        return PassageTarget(
            cursorLineFrame: lineFrameInScrollView, cursorPosition: session.cursorPosition,
            attemptID: attemptID, viewportWidth: scrollGeometry.size.width
        )
    }

    private func reveal(_ cursorLineFrame: CGRect) {
        if let offset = PassageScroll.calculateOffset(
            for: cursorLineFrame, visibleRect: visiblePassageRect,
            panelHeight: Self.passagePanelHeight
        ) {
            passageScrollPosition.scrollTo(y: offset)
        }
    }
}

enum PassageScroll {
    /// Returns `nil` if the line and cursor are visible so the view does not scroll.
    static func calculateOffset(
        for lineFrame: CGRect, visibleRect: CGRect, panelHeight: CGFloat
    ) -> CGFloat? {
        let cursorClearance: CGFloat = 8
        if lineFrame.minY < visibleRect.minY {
            return max(0, lineFrame.minY)
        }
        let cursorBottom = lineFrame.maxY + cursorClearance
        guard cursorBottom > visibleRect.maxY else {
            return nil
        }
        let lineHeight = lineFrame.height + cursorClearance
        let lookAheadHeight = min(lineHeight, max(0, panelHeight - lineHeight))
        return max(0, cursorBottom + lookAheadHeight - panelHeight)
    }
}

/// Marks the text from the cursor onward without adding characters to the passage.
private struct CursorTarget: TextAttribute {
    let isLineBreak: Bool
}

/// Draws a pointer below the cursor without changing character spacing.
private struct PassageRenderer: TextRenderer {
    func draw(layout textLayout: Text.Layout, in context: inout GraphicsContext) {
        var isCursorDrawn = false
        for line in textLayout {
            context.draw(line)
            // Use the first marked part so the pointer follows the cursor as lines wrap.
            guard !isCursorDrawn,
                let cursorRun = line.first(where: {
                    $0[CursorTarget.self] != nil
                })
            else {
                continue
            }
            let bounds = cursorRun.typographicBounds.rect
            let cursorTipX =
                cursorRun[CursorTarget.self]?.isLineBreak == true ? bounds.maxX : bounds.minX
            let cursorTipY = line.typographicBounds.rect.maxY
            var cursorPath = Path()
            cursorPath.move(to: CGPoint(x: cursorTipX, y: cursorTipY))
            cursorPath.addLine(to: CGPoint(x: cursorTipX - 4, y: cursorTipY + 6))
            cursorPath.addLine(to: CGPoint(x: cursorTipX + 4, y: cursorTipY + 6))
            cursorPath.closeSubpath()
            context.fill(cursorPath, with: .color(.blue))
            isCursorDrawn = true
        }
    }
}

#if DEBUG
#Preview("Passage Text with Corrections") {
    PassageTextView(session: PracticeSession.makePreviewSession(), attemptID: 0)
        .padding()
        .frame(width: 580)
}
#endif
