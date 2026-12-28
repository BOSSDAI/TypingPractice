#if os(macOS)
import AppKit
import SwiftUI

/// Sends edits to the practice session and lets AppKit handle the input method editor (IME).
struct TypingInputView: NSViewRepresentable {
    let session: PracticeSession
    let onLoad: (String) -> Void

    // MARK: - Editor Configuration

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = PracticeEditor.scrollableTextView()
        scrollView.drawsBackground = false
        if let editor = scrollView.documentView as? PracticeEditor {
            editor.drawsBackground = false
            editor.session = session
            editor.onLoad = onLoad
            editor.isRichText = false
            // Match the leading edge of the SwiftUI passage text.
            editor.textContainer?.lineFragmentPadding = 0
            editor.font = .preferredFont(forTextStyle: .title1)
            editor.delegate = context.coordinator
            editor.textStorage?.delegate = context.coordinator
            editor.setAccessibilityLabel(String(localized: "跟打输入区"))
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? PracticeEditor else {
            return
        }
        editor.setPracticeEnabled(context.environment.isEnabled)
        editor.isEditable = editor.isSelectable && !session.isCompleted && !session.isPaused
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
        }

        /// Score all changes since the last confirmed edit in a single update.
        func textDidChange(_ notification: Notification) {
            // Wait for the user to confirm the IME text before scoring it.
            guard let editor = notification.object as? NSTextView,
                !editor.hasMarkedText(), !session.isPaused, !session.isCompleted
            else {
                return
            }
            if let storage = editor.textStorage, let firstEditedUTF16Offset,
                firstEditedUTF16Offset <= storage.length,
                let removedCount = removedCharacterCount(fromUTF16Offset: firstEditedUTF16Offset)
            {
                let replacement = storage.mutableString.substring(from: firstEditedUTF16Offset)
                session.replaceCommittedSuffix(removing: removedCount, with: replacement)
            } else {
                // A change without a range, or inside a grapheme, needs the full string.
                session.updateCommittedText(editor.string)
            }
            firstEditedUTF16Offset = nil
            committedUTF16Length = editor.textStorage?.length ?? session.committedText.utf16.count
            updateCursor(in: editor)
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

/// Checks keys typed in this editor before AppKit sends them to the IME.
final class PracticeEditor: NSTextView {
    weak var session: PracticeSession?
    var onLoad: ((String) -> Void)?

    override var acceptsFirstResponder: Bool {
        isSelectable && super.acceptsFirstResponder
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if isSelectable {
            window?.makeFirstResponder(self)
        }
    }

    /// Relinquishes keyboard and clipboard commands while a passage dialog is open.
    ///
    /// - Parameter enabled: Whether the underlying practice workspace can receive input.
    func setPracticeEnabled(_ enabled: Bool) {
        guard isSelectable != enabled else { return }
        if !enabled, window?.firstResponder === self {
            window?.makeFirstResponder(nil)
        }
        isSelectable = enabled
        if enabled {
            window?.makeFirstResponder(self)
        }
    }

    // MARK: - Clipboard Handling

    override func paste(_ sender: Any?) {
        loadPassage(from: .general)
    }

    override func pasteAsPlainText(_ sender: Any?) {
        paste(sender)
    }

    override func pasteAsRichText(_ sender: Any?) {
        paste(sender)
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    /// Pasting loads a new passage. It never adds text to the user's input.
    func loadPassage(from pasteboard: NSPasteboard) {
        guard let text = pasteboard.string(forType: .string),
            !text.allSatisfy(\.isWhitespace)
        else {
            NSSound.beep()
            return
        }
        onLoad?(text)
    }

    // MARK: - Keyboard Handling

    override func keyDown(with event: NSEvent) {
        // Let the IME handle Return and keypad Enter while composing text.
        if event.keyCode == 36 || event.keyCode == 76,
            event.modifierFlags.contains(.shift),
            event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
            !hasMarkedText()
        {
            if !event.isARepeat {
                session?.togglePause()
                if session?.isRunning == true {
                    isEditable = true
                }
            }
            return
        }
        if let session, session.isPaused {
            guard Self.isTypingKey(event) else {
                return
            }
            if event.keyCode != 51 {
                guard let character = event.charactersIgnoringModifiers?.first,
                    character.isLetter || character.isNumber || character.isPunctuation
                        || character.isSymbol
                else {
                    return
                }
            }
            session.togglePause()
            // Restore editing before forwarding this same key to the IME.
            isEditable = true
        }
        if isEditable {
            if event.keyCode == 53 {
                session?.discardPendingKeystrokes()
            } else if Self.isTypingKey(event) {
                session?.recordKeystroke(isBackspace: event.keyCode == 51)
            }
        }
        super.keyDown(with: event)
        if !hasMarkedText() {
            session?.discardPendingKeystrokes()
        }
    }

    static func isTypingKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]) else {
            return false
        }
        switch event.keyCode {
        case 36, 51, 76, 117: return true  // Return, Backspace, keypad Enter, forward Delete.
        default:
            guard let scalar = event.charactersIgnoringModifiers?.unicodeScalars.first else {
                return false
            }
            return !CharacterSet.controlCharacters.contains(scalar)
                && !(0xF700...0xF8FF).contains(scalar.value)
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
