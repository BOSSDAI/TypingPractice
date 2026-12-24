import SwiftUI

/// Highlights committed characters and keeps the next character visible during typing.
struct ReferenceTextView: View {
    let session: PracticeSession
    let attemptID: Int
    private static let referencePanelHeight: CGFloat = 120

    @Environment(\.colorScheme) private var colorScheme
    @State private var referenceScrollPosition = ScrollPosition(edge: .top)
    @State private var visibleReferenceRect = CGRect.zero
    @State private var isReferenceScrollable = false

    var body: some View {
        ScrollView(.vertical) {
            highlightedReferenceText
                .font(.title)
                .lineSpacing(8)
                .textRenderer(PassageRenderer())
                .textSelection(.enabled)
                .overlayPreferenceValue(Text.LayoutKey.self) { textLayouts in
                    if let textLayout = textLayouts.first {
                        GeometryReader { scrollGeometry in
                            let cursorTarget = findReferenceTarget(textLayout, in: scrollGeometry)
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
        .scrollPosition($referenceScrollPosition)
        .onChange(of: ObjectIdentifier(session)) {
            // Loading replaces the session, even when the passage text is identical.
            referenceScrollPosition.scrollTo(edge: .top)
        }
        .scrollDisabled(!isReferenceScrollable)
        .scrollBounceBehavior(.basedOnSize, axes: .vertical)
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentSize.height > $0.containerSize.height
        } action: { _, isScrollable in
            isReferenceScrollable = isScrollable
            if !isScrollable {
                referenceScrollPosition.scrollTo(edge: .top)
            }
        }
        .onScrollGeometryChange(for: CGRect.self) {
            $0.visibleRect
        } action: { _, visibleRect in
            visibleReferenceRect = visibleRect
        }
        .frame(height: Self.referencePanelHeight)
        .padding(.horizontal, -4)
    }

    /// The scored passage with a cursor target only while the attempt is active.
    private var highlightedReferenceText: Text {
        var attributedPassage = AttributedString(session.referenceText)
        var characterStartIndex = attributedPassage.startIndex
        let highlightOpacity = colorScheme == .dark ? 0.36 : 0.26
        let afterCorrectionBackground = Color.indigo.opacity(colorScheme == .dark ? 0.43 : 0.26)
        for (characterPosition, isCorrect) in session.currentCorrectnessByPosition.enumerated() {
            let characterEndIndex = attributedPassage.characters.index(after: characterStartIndex)
            let matchingCharacterBackground =
                session.positionsEverIncorrect.contains(characterPosition)
                ? afterCorrectionBackground : Color.green.opacity(highlightOpacity)
            attributedPassage[characterStartIndex..<characterEndIndex].backgroundColor =
                isCorrect ? matchingCharacterBackground : Color.red.opacity(highlightOpacity)
            characterStartIndex = characterEndIndex
        }
        guard !session.isCompleted else {
            return Text(attributedPassage)
        }
        let cursorIndex = attributedPassage.characters.index(
            attributedPassage.startIndex, offsetBy: session.cursorPosition)
        // Newlines have no visible run. Anchor the pointer to the preceding character.
        let isLineBreak = attributedPassage.characters[cursorIndex...].first?.isNewline == true
        let targetIndex =
            isLineBreak ? attributedPassage.characters.index(before: cursorIndex) : cursorIndex
        let beforeTarget = Text(AttributedString(attributedPassage[..<targetIndex]))
        let fromTarget = Text(AttributedString(attributedPassage[targetIndex...]))
            .customAttribute(CursorTarget(isLineBreak: isLineBreak))
        return Text("\(beforeTarget)\(fromTarget)")
    }

    // MARK: - Reference Scrolling

    /// Track edits independently of scrolling so the reader can browse between keystrokes.
    private struct ReferenceTarget: Equatable {
        let cursorLineFrame: CGRect
        let cursorPosition: Int
        let attemptID: Int
        let viewportWidth: CGFloat
    }

    private func findReferenceTarget(
        _ anchoredLayout: Text.LayoutKey.AnchoredLayout, in scrollGeometry: GeometryProxy
    ) -> ReferenceTarget {
        let cursorLine =
            anchoredLayout.layout.first { line in
                line.contains {
                    $0[CursorTarget.self] != nil
                }
            } ?? anchoredLayout.layout.last
        let localLineBounds = cursorLine?.typographicBounds.rect ?? .zero
        let lineFrameInScrollView = localLineBounds.offsetBy(
            dx: 0, dy: scrollGeometry[anchoredLayout.origin].y)
        return ReferenceTarget(
            cursorLineFrame: lineFrameInScrollView, cursorPosition: session.cursorPosition,
            attemptID: attemptID, viewportWidth: scrollGeometry.size.width
        )
    }

    private func reveal(_ cursorLineFrame: CGRect) {
        if let offset = ReferenceScroll.calculateOffset(
            for: cursorLineFrame, visibleRect: visibleReferenceRect,
            panelHeight: Self.referencePanelHeight
        ) {
            referenceScrollPosition.scrollTo(y: offset)
        }
    }
}

enum ReferenceScroll {
    /// Returns nil when the line and its cursor already fit, preserving manual scrolling.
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

/// Marks the suffix starting at the caret without inserting a character into the passage.
private struct CursorTarget: TextAttribute {
    let isLineBreak: Bool
}

/// Draws a pointer below the caret without changing character spacing.
private struct PassageRenderer: TextRenderer {
    func draw(layout textLayout: Text.Layout, in context: inout GraphicsContext) {
        var isCursorDrawn = false
        for line in textLayout {
            context.draw(line)
            // Use the first marked run so the pointer follows wrapping without taking up space.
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
#Preview("Reference Text with Corrections") {
    let session: PracticeSession = {
        let session = PracticeSession(referenceText: PracticeConfiguration.initialPassage)
        session.updateCommittedText("清城")
        session.updateCommittedText("清晨，阳光川")
        return session
    }()
    ReferenceTextView(session: session, attemptID: 0)
        .padding()
        .frame(width: 580)
}
#endif
