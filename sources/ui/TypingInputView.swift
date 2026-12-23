#if os(macOS)
import AppKit
import SwiftUI

/// Observes only this editor's key events before AppKit handles composition.
private final class PracticeEditor: NSTextView {
    weak var session: PracticeSession?

    override func keyDown(with event: NSEvent) {
        if isEditable {
            if event.keyCode == 53 {
                session?.cancelComposition()
            } else if Self.isTypingKey(event) {
                session?.recordKey(isBackspace: event.keyCode == 51)
            }
        }
        super.keyDown(with: event)
        if !hasMarkedText() { session?.cancelComposition() }
    }

    static func isTypingKey(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]) else { return false }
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

/// Bridges AppKit editing events to the session while the editor owns IME composition.
struct TypingInputView: NSViewRepresentable {
    /// The window's practice session, shared with the reference view.
    let session: PracticeSession

    /// Creates the plain-text editor with its leading edge aligned to the passage.
    ///
    /// - Parameter context: The SwiftUI context supplying the editor delegate.
    /// - Returns: A scroll view containing the configured text editor.
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = PracticeEditor.scrollableTextView()
        if let editor = scrollView.documentView as? PracticeEditor {
            editor.session = session
            editor.isRichText = false
            editor.textContainer?.lineFragmentPadding = 0
            editor.font = .preferredFont(forTextStyle: .title2)
            editor.delegate = context.coordinator
            editor.setAccessibilityLabel(String(localized: "跟打输入区"))
        }
        return scrollView
    }

    /// Locks the editor on completion without replacing its text or selection.
    ///
    /// - Parameters:
    ///   - scrollView: The container returned by `makeNSView(context:)`.
    ///   - context: The current SwiftUI update context.
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let editor = scrollView.documentView as? NSTextView else { return }
        // SwiftUI refreshes must leave the IME's composition and selection intact.
        editor.isEditable = !session.isComplete
    }

    /// - Returns: The delegate that forwards committed edits and caret movements to this session.
    func makeCoordinator() -> Coordinator {
        Coordinator(session: session)
    }

    /// Keeps the reference pointer and score in sync with AppKit editing events.
    final class Coordinator: NSObject, NSTextViewDelegate {
        /// The session associated with this editor for its lifetime.
        let session: PracticeSession

        /// - Parameter session: The destination for edits and selection changes.
        init(session: PracticeSession) {
            self.session = session
        }

        /// Rescores the text once the input method confirms it.
        ///
        /// - Parameter notification: An edit notification whose object is the text view.
        func textDidChange(_ notification: Notification) {
            // Marked text can change as the typist selects candidates. Wait for confirmation.
            guard let editor = notification.object as? NSTextView,
                  !editor.hasMarkedText() else { return }
            session.update(committedText: editor.string)
            updateCursor(in: editor)
        }

        /// Tracks caret movement independently of text edits.
        ///
        /// - Parameter notification: A selection change from the active text view.
        func textViewDidChangeSelection(_ notification: Notification) {
            // A selection notification can arrive before the corresponding text change.
            guard let editor = notification.object as? NSTextView,
                  !editor.hasMarkedText(), editor.string == session.input else { return }
            updateCursor(in: editor)
        }

        /// Positions the reference pointer at the start of the selection.
        ///
        /// - Parameter editor: The text view whose contents match the session input.
        private func updateCursor(in editor: NSTextView) {
            // AppKit selection offsets use UTF-16, while scoring uses Swift characters.
            let text = editor.string
            guard let selection = Range(editor.selectedRange(), in: text) else { return }
            session.moveCursor(to: text[..<selection.lowerBound].count)
        }
    }
}
#endif
