import Carbon.HIToolbox

/// Global hotkey via Carbon: needs no Accessibility permission.
/// shortcut: fixed to ⌃⌥⌘I, no UI to rebind; add a recorder if Eitan wants another key.
final class Hotkey {
    static let display = "⌃⌥⌘I"
    private var ref: EventHotKeyRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, ctx in
            Unmanaged<Hotkey>.fromOpaque(ctx!).takeUnretainedValue().action()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: OSType(0x69504453), id: 1) // 'iPDS'
        RegisterEventHotKey(UInt32(kVK_ANSI_I), UInt32(controlKey | optionKey | cmdKey), id,
                            GetApplicationEventTarget(), 0, &ref)
    }
}
