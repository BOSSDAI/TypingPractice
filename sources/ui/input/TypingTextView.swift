#if os(macOS)
import AppKit

/// Checks keys typed in this editor before AppKit sends them to the IME.
final class TypingTextView: NSTextView {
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
