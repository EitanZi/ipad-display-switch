import AppKit
import Carbon.HIToolbox

/// A global shortcut in Carbon terms, plus a human-readable label like "⌃⌥⌘I".
public struct HotkeyCombo: Equatable, Sendable {
    public let keyCode: UInt32
    public let modifiers: UInt32   // Carbon: cmdKey | optionKey | controlKey | shiftKey
    public let display: String

    public static let `default` = HotkeyCombo(keyCode: UInt32(kVK_ANSI_I), modifiers: UInt32(controlKey | optionKey | cmdKey), display: "⌃⌥⌘I")

    public init(keyCode: UInt32, modifiers: UInt32, display: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.display = display
    }

    /// Builds a combo from a recorded key press. Returns nil unless ⌘, ⌥ or ⌃ is held:
    /// a bare key or Shift+key as a global hotkey would hijack normal typing.
    /// Rebuilds the label from stored key code and Carbon modifiers.
    @MainActor
    public init(keyCode: UInt32, modifiers: UInt32) {
        var label = ""
        if modifiers & UInt32(controlKey) != 0 { label += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { label += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { label += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { label += "⌘" }
        self.init(keyCode: keyCode, modifiers: modifiers, display: label + Self.keyName(UInt16(keyCode), nil))
    }

    /// Main actor only: the keyboard-layout (TIS) calls abort off the main thread.
    @MainActor
    public init?(keyCode: UInt16, flags: NSEvent.ModifierFlags, characters: String?) {
        let f = flags.intersection(.deviceIndependentFlagsMask)
        guard !f.isDisjoint(with: [.command, .option, .control]) else { return nil }
        var mods: UInt32 = 0, label = ""
        if f.contains(.control) { mods |= UInt32(controlKey); label += "⌃" }
        if f.contains(.option) { mods |= UInt32(optionKey); label += "⌥" }
        if f.contains(.shift) { mods |= UInt32(shiftKey); label += "⇧" }
        if f.contains(.command) { mods |= UInt32(cmdKey); label += "⌘" }
        self.init(keyCode: UInt32(keyCode), modifiers: mods, display: label + Self.keyName(keyCode, characters))
    }

    @MainActor static func keyName(_ code: UInt16, _ chars: String?) -> String {
        let named: [Int: String] = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫",
                                    kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
                                    kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
                                    kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12"]
        if let n = named[Int(code)] { return n }
        // Label by the Latin layout, so a combo recorded in Russian shows "S", not "Ы" (the hotkey itself is layout-independent).
        if let latin = asciiCharacter(for: code) { return latin.uppercased() }
        if let c = chars, let scalar = c.unicodeScalars.first, !(0xF700...0xF8FF).contains(scalar.value) { return c.uppercased() }
        return "Key \(code)"
    }

    @MainActor private static func asciiCharacter(for code: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var length = 0
        let status = data.withUnsafeBytes { buf in
            UCKeyTranslate(buf.bindMemory(to: UCKeyboardLayout.self).baseAddress, code, UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, chars.count, &length, &chars)
        }
        guard status == noErr, length > 0 else { return nil }
        let s = String(utf16CodeUnits: chars, count: length)
        return s.unicodeScalars.allSatisfy({ $0.isASCII && $0.value > 32 }) ? s : nil
    }
}
