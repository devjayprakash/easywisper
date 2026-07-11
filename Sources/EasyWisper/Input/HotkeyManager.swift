import Foundation
import CoreGraphics
import AppKit

/// Detects a global "hold-to-record" hotkey using a listen-only CGEvent tap.
/// The hotkey is a single modifier key (e.g. Right ⌘); `onPress` fires when it goes
/// down and `onRelease` when it comes up. Requires Input Monitoring permission.
final class HotkeyManager {

    struct HotKey: Identifiable, Equatable {
        let id: Int
        let keyCode: Int64
        let flag: CGEventFlags
        let name: String
    }

    /// Modifier-only presets. keyCodes are the physical (often right-hand) modifier keys.
    static let presets: [HotKey] = [
        HotKey(id: 0, keyCode: 54, flag: .maskCommand,     name: "Right ⌘"),
        HotKey(id: 1, keyCode: 61, flag: .maskAlternate,   name: "Right ⌥"),
        HotKey(id: 2, keyCode: 62, flag: .maskControl,     name: "Right ⌃"),
        HotKey(id: 3, keyCode: 63, flag: .maskSecondaryFn, name: "fn"),
        HotKey(id: 4, keyCode: 55, flag: .maskCommand,     name: "Left ⌘"),
    ]

    var hotKey: HotKey = presets[0]
    var onPress: () -> Void = {}
    var onRelease: () -> Void = {}

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isDown = false

    var isRunning: Bool { eventTap != nil }

    /// Installs the event tap. Returns false if it could not be created
    /// (typically because Input Monitoring permission is missing).
    @discardableResult
    func start() -> Bool {
        guard eventTap == nil else { return true }

        let mask = (1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
            manager.handle(type: type, event: event)
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else {
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isDown = false
    }

    /// Re-installs the tap so a changed hotkey / newly granted permission takes effect.
    func restart() {
        stop()
        _ = start()
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        guard type == .flagsChanged else { return }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == hotKey.keyCode else { return }

        let down = event.flags.contains(hotKey.flag)
        if down && !isDown {
            isDown = true
            DispatchQueue.main.async { [weak self] in self?.onPress() }
        } else if !down && isDown {
            isDown = false
            DispatchQueue.main.async { [weak self] in self?.onRelease() }
        }
    }
}
