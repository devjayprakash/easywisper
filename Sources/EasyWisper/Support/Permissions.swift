import Foundation
import AppKit
import AVFoundation
import ApplicationServices
import CoreGraphics

/// Centralised checks/requests for the three permissions EasyWisper needs:
/// - Microphone: to record audio.
/// - Input Monitoring: for the global-hotkey CGEvent tap.
/// - Accessibility: to synthesize the ⌘V paste keystroke into the focused app.
enum Permissions {

    // MARK: Microphone

    static var microphoneAuthorized: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static func requestMicrophone() async -> Bool {
        if microphoneAuthorized { return true }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    // MARK: Input Monitoring (keyboard event tap)

    static var inputMonitoringAuthorized: Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    static func requestInputMonitoring() -> Bool {
        // Prompts the user (and adds the app to System Settings ▸ Privacy ▸ Input Monitoring).
        CGRequestListenEventAccess()
    }

    // MARK: Accessibility (synthesizing key events into other apps)

    static var accessibilityAuthorized: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccessibility(prompt: Bool = true) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Opens the relevant System Settings privacy pane.
    static func openPrivacySettings(_ pane: PrivacyPane) {
        guard let url = URL(string: pane.urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    enum PrivacyPane {
        case microphone, inputMonitoring, accessibility

        var urlString: String {
            switch self {
            case .microphone:
                return "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            case .inputMonitoring:
                return "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
            case .accessibility:
                return "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            }
        }
    }
}
