import AppKit
import Carbon.HIToolbox
import IPadSwitchCore

/// Global hotkey via Carbon: needs no Accessibility permission.
final class Hotkey {
    private var ref: EventHotKeyRef?
    private(set) var combo: HotkeyCombo
    private let action: () -> Void

    init(combo: HotkeyCombo, action: @escaping () -> Void) {
        self.combo = combo
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            Unmanaged<Hotkey>.fromOpaque(ctx!).takeUnretainedValue().action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        register(combo)
    }

    /// Returns false if macOS refuses the combo (e.g. another app already owns it); the old one stays active then.
    @discardableResult
    func register(_ new: HotkeyCombo) -> Bool {
        let old = combo
        unregister()
        var newRef: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x69504453), id: 1) // 'iPDS'
        if RegisterEventHotKey(new.keyCode, new.modifiers, id, GetApplicationEventTarget(), 0, &newRef) == noErr {
            ref = newRef
            combo = new
            return true
        }
        if new != old { register(old) }
        return false
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}

/// Small panel that captures the next shortcut. Esc cancels.
@MainActor
final class HotkeyRecorder {
    private var panel: NSPanel?
    private var monitor: Any?

    func record(current: String, completion: @escaping (HotkeyCombo?) -> Void) {
        let label = NSTextField(wrappingLabelWithString: "Press the new shortcut for switching the iPad.\nIt must include ⌘, ⌥ or ⌃. Esc cancels.\n\nCurrent: \(current)")
        label.alignment = .center
        label.frame = NSRect(x: 20, y: 20, width: 320, height: 90)
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 130), styleMask: [.titled], backing: .buffered, defer: false)
        panel.title = "Change Hotkey"
        panel.contentView?.addSubview(label)
        panel.center()
        panel.isReleasedWhenClosed = false
        self.panel = panel

        let finish: (HotkeyCombo?) -> Void = { [weak self] combo in
            if let m = self?.monitor { NSEvent.removeMonitor(m) }
            self?.monitor = nil
            self?.panel?.close()
            self?.panel = nil
            completion(combo)
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) { finish(nil); return nil }
            if let combo = HotkeyCombo(keyCode: event.keyCode, flags: event.modifierFlags, characters: event.charactersIgnoringModifiers) {
                finish(combo)
            } else {
                NSSound.beep()
            }
            return nil
        }
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }
}
