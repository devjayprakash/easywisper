import Foundation
import AppKit
import CoreGraphics

/// Inserts transcribed text into the frontmost app by placing it on the pasteboard and
/// synthesizing a ⌘V keystroke. Requires Accessibility permission. The previous pasteboard
/// contents are restored shortly afterwards.
enum TextInjector {

    private static let vKeyCode: CGKeyCode = 9 // "v"

    static func paste(_ text: String) {
        guard !text.isEmpty else { return }

        let pasteboard = NSPasteboard.general
        let previous = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        // Give the pasteboard a moment, then fire ⌘V.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            sendPasteKeystroke()

            // Restore the user's previous clipboard contents.
            if let previous {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    pasteboard.clearContents()
                    pasteboard.setString(previous, forType: .string)
                }
            }
        }
    }

    /// Copies text to the clipboard without pasting (fallback when Accessibility is denied).
    static func copyToClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func sendPasteKeystroke() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgAnnotatedSessionEventTap)
        up?.post(tap: .cgAnnotatedSessionEventTap)
    }
}
