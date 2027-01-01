#if os(macOS)
import AppKit
import Combine

/// Checks keys typed in this editor before AppKit sends them to the IME.
final class TypingTextView: NSTextView {
    weak var pairedView: PairedLinesView?

    /// Keep the input method's candidate window beside the visible insertion point.
    override func firstRect(
        forCharacterRange range: NSRange, actualRange: NSRangePointer?
    ) -> NSRect {
        if let pairedView, let window, let rect = pairedView.caretRect {
            actualRange?.pointee = range
            return window.convertToScreen(pairedView.convert(rect, to: nil))
        }
        return super.firstRect(forCharacterRange: range, actualRange: actualRange)
    }

    override func setMarkedText(
        _ string: Any, selectedRange: NSRange, replacementRange: NSRange
    ) {
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
        pairedView?.refresh()
    }

    override func unmarkText() {
        super.unmarkText()
        pairedView?.refresh()
    }

    weak var session: PracticeSession?
    var onLoad: ((String) -> Void)?
    var onFocusChange: ((Bool) -> Void)?
    private var windowActivity: AnyCancellable?

    // MARK: - Keyboard Focus

    /// Pausing or leaving the editor mid-composition could turn unconfirmed input into plain text.
    static var isComposingInKeyWindow: Bool {
        (NSApp.keyWindow?.firstResponder as? TypingTextView)?.hasMarkedText() == true
    }

    override var acceptsFirstResponder: Bool {
        isSelectable && super.acceptsFirstResponder
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        windowActivity = nil
        guard let window else { return }
        let notifications = NotificationCenter.default
        windowActivity = notifications.publisher(
            for: NSWindow.didBecomeKeyNotification, object: window
        )
        .merge(
            with: notifications.publisher(for: NSWindow.didResignKeyNotification, object: window)
        )
        .sink { [weak self] _ in self?.updateFocus() }
        if isSelectable {
            window.makeFirstResponder(self)
        }
        updateFocus()
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        updateFocus()
        return true
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        updateFocus()
        return true
    }

    /// Wait for AppKit to finish changing responders. A retry can detach the old editor first.
    private func updateFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window else { return }
            pairedView?.needsDisplay = true
            onFocusChange?(window.isKeyWindow && window.firstResponder === self)
        }
    }

    /// Relinquishes keyboard and clipboard commands while the practice panels are inactive.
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

    // MARK: - Paired line navigation

    override func moveUp(_ sender: Any?) {
        if pairedView?.moveVertically(by: -1, extending: false) != true { super.moveUp(sender) }
    }

    override func moveDown(_ sender: Any?) {
        if pairedView?.moveVertically(by: 1, extending: false) != true { super.moveDown(sender) }
    }

    override func moveUpAndModifySelection(_ sender: Any?) {
        if pairedView?.moveVertically(by: -1, extending: true) != true {
            super.moveUpAndModifySelection(sender)
        }
    }

    override func moveDownAndModifySelection(_ sender: Any?) {
        if pairedView?.moveVertically(by: 1, extending: true) != true {
            super.moveDownAndModifySelection(sender)
        }
    }

    // MARK: - Keyboard Handling

    override func keyDown(with event: NSEvent) {
        // Block both ways of discarding input before clearing pending keystrokes or calling the IME.
        let isBackspace = event.keyCode == 51
        let isEscape = event.keyCode == 53
        if session?.isBackspaceDisabled == true && (isBackspace || isEscape) { return }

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
            if !isBackspace {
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
            if isEscape {
                session?.discardPendingKeystrokes()
            } else if Self.isTypingKey(event) {
                session?.recordKeystroke(
                    isBackspace: isBackspace, isComposing: hasMarkedText())
            }
        }
        super.keyDown(with: event)
        if !hasMarkedText() {
            session?.finishUnmarkedKey()
        }
    }

    /// Returns whether the key counts toward the attempt's keystroke statistics.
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
#endif
