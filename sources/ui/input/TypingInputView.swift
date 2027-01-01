#if os(macOS)
import AppKit
import SwiftUI

/// Sends edits to the practice session and lets AppKit handle the input method editor (IME).
struct TypingInputView: NSViewRepresentable {
    let session: PracticeSession
    var isFocused: Binding<Bool> = .constant(false)
    var pairedLines = false
    var showsHint: Binding<Bool> = .constant(false)
    let onLoad: (String) -> Void

    // MARK: - Editor Configuration

    func makeNSView(context: Context) -> PracticeEditorHost {
        let host = PracticeEditorHost(frame: .zero)
        let scrollView = host.input
        scrollView.drawsBackground = false
        if let editor = scrollView.documentView as? TypingTextView {
            editor.drawsBackground = false
            editor.session = session
            editor.textContentStorage?.delegate = editor
            editor.textLayoutManager?.delegate = editor
            editor.onLoad = onLoad
            editor.onFocusChange = { [isFocused] in isFocused.wrappedValue = $0 }
            editor.isRichText = false
            // Match the leading edge of the SwiftUI passage text.
            editor.textContainer?.lineFragmentPadding = 0
            editor.font = context.environment.practiceFont
            // Match the passage's typesetting even when the input is only a partial paragraph.
            editor.typingAttributes[NSAttributedString.Key(kCTLanguageAttributeName as String)] =
                AppTheme.practiceLayoutLanguage
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            paragraph.lineBreakStrategy = []
            paragraph.lineSpacing = AppTheme.practiceLineSpacing
            editor.defaultParagraphStyle = paragraph
            editor.typingAttributes[.paragraphStyle] = paragraph
            editor.delegate = context.coordinator
            editor.textStorage?.delegate = context.coordinator
            editor.setAccessibilityLabel(String(localized: "跟打输入区"))
        }
        return host
    }

    func updateNSView(_ host: PracticeEditorHost, context: Context) {
        guard let editor = host.input.documentView as? TypingTextView else {
            return
        }
        if editor.font != context.environment.practiceFont {
            editor.font = context.environment.practiceFont
        }
        editor.setPracticeEnabled(context.environment.isEnabled)
        editor.isEditable = editor.isSelectable && !session.isCompleted && !session.isPaused
        host.displayPairs(pairedLines, hint: showsHint)
    }

    // MARK: - Coordinator

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    /// Keeps the passage cursor and score in sync with AppKit editing events.
    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        let session: PracticeSession
        private var committedUTF16Length: Int
        private var firstEditedUTF16Offset: Int?
        private var trailingUTF16Count: Int?

        init(session: PracticeSession) {
            self.session = session
            committedUTF16Length = session.committedText.utf16.count
        }

        /// An IME may replace the marked text several times before confirming a single edit.
        func textStorage(
            _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange, changeInLength delta: Int
        ) {
            guard editedMask.contains(.editedCharacters) else {
                return
            }
            firstEditedUTF16Offset = min(
                firstEditedUTF16Offset ?? committedUTF16Length, editedRange.location)
            // Text after every marked-text update is outside the eventual commit.
            let trailingCount = textStorage.length - NSMaxRange(editedRange)
            trailingUTF16Count = min(trailingUTF16Count ?? committedUTF16Length, trailingCount)
        }

        /// Score all changes since the last confirmed edit in a single update.
        func textDidChange(_ notification: Notification) {
            // Wait for the user to confirm the IME text before scoring it.
            guard let editor = notification.object as? NSTextView,
                !editor.hasMarkedText(), !session.isPaused, !session.isCompleted
            else {
                return
            }
            let previousCount = session.committedCharacterCount
            if let storage = editor.textStorage, let firstEditedUTF16Offset,
                firstEditedUTF16Offset <= storage.length,
                let removedCount = removedCharacterCount(fromUTF16Offset: firstEditedUTF16Offset)
            {
                let replacement = storage.mutableString.substring(from: firstEditedUTF16Offset)
                session.replaceCommittedSuffix(
                    removing: removedCount, with: replacement,
                    unchangedTrailingCount: unchangedTrailingCount(in: replacement))
            } else {
                // A change without a range, or inside a grapheme, needs the full string.
                session.updateCommittedText(editor.string)
            }
            // A middle insertion or deletion shifts the passage positions of later paragraphs.
            if let offset = firstEditedUTF16Offset, offset < committedUTF16Length,
                previousCount != session.committedCharacterCount,
                let storage = editor.textStorage, offset < storage.length
            {
                storage.edited(
                    .editedAttributes, range: NSRange(offset..<storage.length), changeInLength: 0)
            }
            firstEditedUTF16Offset = nil
            trailingUTF16Count = nil
            committedUTF16Length = editor.textStorage?.length ?? session.committedText.utf16.count
            updateCursor(in: editor)
        }

        /// Converts the untouched tail to Swift characters without scanning the typed prefix.
        private func unchangedTrailingCount(in replacement: String) -> Int? {
            guard let trailingUTF16Count, trailingUTF16Count >= 0 else { return nil }
            if trailingUTF16Count == 0 { return 0 }
            let text = replacement.utf16
            guard
                let offset = text.index(
                    text.endIndex, offsetBy: -trailingUTF16Count, limitedBy: text.startIndex),
                let boundary = offset.samePosition(in: replacement)
            else { return nil }
            return replacement[boundary...].count
        }

        /// Counts Swift characters removed from the last committed input.
        ///
        /// - Parameter offset: The first edited UTF-16 offset reported by AppKit.
        /// - Returns: The suffix length, or nil if the edit starts inside a character.
        private func removedCharacterCount(fromUTF16Offset offset: Int) -> Int? {
            if offset == committedUTF16Length {
                return 0
            }
            let text = session.committedText
            guard
                let index = text.utf16.index(
                    text.utf16.endIndex, offsetBy: offset - committedUTF16Length,
                    limitedBy: text.utf16.startIndex),
                let boundary = index.samePosition(in: text)
            else {
                return nil
            }
            return text[boundary...].count
        }

        /// AppKit can report the selection before confirming an edit of the same length.
        func textViewDidChangeSelection(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView,
                !editor.hasMarkedText(), editor.textStorage?.length == committedUTF16Length,
                firstEditedUTF16Offset == nil || editor.string == session.committedText
            else {
                return
            }
            updateCursor(in: editor)
        }

        /// Positions the passage cursor at the start of the selection.
        private func updateCursor(in editor: NSTextView) {
            defer { (editor as? TypingTextView)?.pairedView?.refresh() }
            if editor.selectedRange().location == committedUTF16Length {
                session.movePassageCursor(to: session.committedCharacterCount)
                return
            }
            // AppKit selection offsets use UTF-16, while scoring uses Swift characters.
            let text = editor.string
            guard let selection = Range(editor.selectedRange(), in: text) else {
                return
            }
            session.movePassageCursor(to: text[..<selection.lowerBound].count)
        }
    }
}

#Preview("Typing Input") {
    @Previewable @State var session = PracticeSession(
        passageText: PracticeConfiguration.initialPassageText)
    TypingInputView(session: session) { passageText in
        session = PracticeSession(passageText: passageText)
    }
    .id(ObjectIdentifier(session))
    .frame(width: 540, height: 120)
}
#endif
