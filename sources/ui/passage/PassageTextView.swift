import SwiftUI

/// Highlights committed characters and turns the page as the cursor approaches the bottom.
struct PassageTextView: View {
    let session: PracticeSession
    let attemptID: Int

    // Extend the scroll clip into the panel padding without narrowing the text.
    private let cursorMargin: CGFloat = 4
    private let returnMarkMargin: CGFloat = 24

    // Reserve room for the cursor line and its two neighbors.
    @ScaledMetric(relativeTo: .title) private var minimumPassageHeight: CGFloat = 108

    #if os(macOS)
    @Environment(\.practiceFont) private var practiceFont
    #endif
    @Environment(\.colorScheme) private var colorScheme
    @State private var passageScrollPosition = ScrollPosition(edge: .top)
    @State private var pageBottom: CGFloat = 0
    @State private var visiblePassageRect = CGRect.zero
    @State private var isPassageScrollable = false
    @State private var hintAnchor: HintAnchor?

    var body: some View {
        ScrollView(.vertical) {
            highlightedPassageText
                #if os(macOS)
                .font(Font(practiceFont))
                #else
                .font(.title)
                #endif
                .lineSpacing(AppTheme.practiceLineSpacing)
                .textRenderer(PassageRenderer(practiceTerms: session.passage.practiceTerms))
                .textSelection(.enabled)
                .overlayPreferenceValue(Text.LayoutKey.self) { textLayouts in
                    if let textLayout = textLayouts.first {
                        GeometryReader { scrollGeometry in
                            let cursorTarget = findPassageTarget(textLayout, in: scrollGeometry)
                            let anchor = cursorTarget.resolveHintAnchor(continuing: hintAnchor)
                            Color.clear
                                .preference(
                                    key: PassagePageTurnHint.self,
                                    value: anchor != nil
                                        && cursorTarget.willTurnPageOnNextLine(
                                            in: visiblePassageRect)
                                )
                                .onChange(of: anchor, initial: true) { hintAnchor = anchor }
                                .onChange(of: cursorTarget, initial: true) {
                                    reveal(cursorTarget.lines)
                                }
                        }
                        .allowsHitTesting(false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, PassageScroll.cursorClearance)
                // Allow a short final page to start at the previous line too.
                .frame(minHeight: pageBottom, alignment: .top)
                .padding(.leading, cursorMargin)
                .padding(.trailing, returnMarkMargin)
        }
        .scrollPosition($passageScrollPosition)
        .onChange(of: ObjectIdentifier(session)) {
            // Loading starts a new session even if the text is the same.
            pageBottom = 0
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
        } action: { previousRect, visibleRect in
            // Reflow can change the position and length of the last page.
            if previousRect.size != visibleRect.size {
                pageBottom = 0
            }
            visiblePassageRect = visibleRect
        }
        .frame(minHeight: minimumPassageHeight, maxHeight: .infinity)
        .padding(.leading, -cursorMargin)
        .padding(.trailing, -returnMarkMargin)
    }

    /// Shows which characters match and hides the cursor when practice ends.
    private var highlightedPassageText: Text {
        var attributedPassageText = PassageHighlighter(colorScheme: colorScheme).highlight(session)
        attributedPassageText.languageIdentifier = AppTheme.practiceLayoutLanguage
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
            .customAttribute(PassageCursorTarget(isLineBreak: isLineBreak))
        return Text("\(beforeTarget)\(fromTarget)")
    }

    // MARK: - Passage Scrolling

    /// Identifies the cursor across reflow and the visual line as typing continues.
    private struct HintAnchor: Equatable {
        let attemptID: Int
        let position: Int
        let lineIndex: Int
    }

    /// Track edits separately so the user can scroll between keystrokes.
    private struct PassageTarget: Equatable {
        let lines: PassageScroll
        let upcomingLines: PassageScroll
        let isInSecondHalf: Bool
        let cursor: HintAnchor
        let viewportSize: CGSize

        /// Resizing can put the same character back in the first half of the line.
        func resolveHintAnchor(continuing previous: HintAnchor?) -> HintAnchor? {
            if isInSecondHalf {
                return cursor
            }
            guard let previous, previous.attemptID == cursor.attemptID else {
                return nil
            }
            let samePosition = previous.position == cursor.position
            let typingOnSameLine =
                previous.lineIndex == cursor.lineIndex
                && previous.position < cursor.position
            return samePosition || typingOnSameLine ? cursor : nil
        }

        /// Warns only when entering the next line would actually move the page.
        func willTurnPageOnNextLine(in viewport: CGRect) -> Bool {
            guard upcomingLines.nextLine != nil,
                lines.cursorLine.minY >= viewport.minY, lines.cursorLine.maxY <= viewport.maxY,
                let offset = upcomingLines.calculateOffset(in: viewport)
            else {
                return false
            }
            return offset > viewport.minY
        }
    }

    private func findPassageTarget(
        _ anchoredLayout: Text.LayoutKey.AnchoredLayout, in scrollGeometry: GeometryProxy
    ) -> PassageTarget {
        let layout = anchoredLayout.layout
        let cursorIndex =
            layout.firstIndex { line in
                line.contains { $0[PassageCursorTarget.self] != nil }
            } ?? (layout.endIndex - 1)
        let origin = scrollGeometry[anchoredLayout.origin]

        func lineFrame(at index: Int) -> CGRect? {
            guard layout.indices.contains(index) else {
                return nil
            }
            return layout[index].typographicBounds.rect.offsetBy(dx: 0, dy: origin.y)
        }

        func lines(at index: Int) -> PassageScroll {
            PassageScroll(
                previousLine: lineFrame(at: index - 1),
                cursorLine: lineFrame(at: index) ?? .zero,
                nextLine: lineFrame(at: index + 1),
                secondLineAhead: lineFrame(at: index + 2))
        }

        let isNearLineEnd =
            layout.indices.contains(cursorIndex)
            && isInSecondHalf(of: layout[cursorIndex])
        return PassageTarget(
            lines: lines(at: cursorIndex),
            upcomingLines: lines(at: cursorIndex + 1), isInSecondHalf: isNearLineEnd,
            cursor: HintAnchor(
                attemptID: attemptID, position: session.cursorPosition, lineIndex: cursorIndex),
            viewportSize: visiblePassageRect.size)
    }

    /// Give the warning half a visual line, even when the input method commits several words.
    private func isInSecondHalf(of line: Text.Layout.Line) -> Bool {
        var typedGlyphs = 0
        var remainingGlyphs = 0
        for run in line {
            if run[PassageCursorTarget.self] == nil {
                typedGlyphs += run.count
            } else {
                remainingGlyphs += run.count
            }
        }
        return remainingGlyphs > 0 && remainingGlyphs <= typedGlyphs + 1
    }

    private func reveal(_ lines: PassageScroll) {
        if let offset = lines.calculateOffset(in: visiblePassageRect) {
            pageBottom = offset > 0 ? offset + visiblePassageRect.height : 0
            passageScrollPosition.scrollTo(y: offset)
        }
    }
}

/// Passes the page-turn warning to the footer without changing the text layout.
struct PassagePageTurnHint: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

#if DEBUG
#Preview("Passage Text with Corrections") {
    PassageTextView(session: PracticeSession.makePreviewSession(), attemptID: 0)
        .padding()
        .frame(width: 580)
}
#endif
