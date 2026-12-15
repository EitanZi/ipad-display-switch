import AppKit
import Carbon.HIToolbox
import Testing
@testable import IPadSwitchCore

@Test @MainActor func recordsControlOptionCommandI() {
    let c = HotkeyCombo(keyCode: UInt16(kVK_ANSI_I), flags: [.control, .option, .command], characters: "i")
    #expect(c == HotkeyCombo.default)
}

@Test @MainActor func rejectsShortcutWithoutCommandOptionOrControl() {
    #expect(HotkeyCombo(keyCode: UInt16(kVK_ANSI_I), flags: [], characters: "i") == nil)
    #expect(HotkeyCombo(keyCode: UInt16(kVK_ANSI_I), flags: [.shift], characters: "I") == nil)
}

@Test @MainActor func labelsSpecialKeys() {
    #expect(HotkeyCombo(keyCode: UInt16(kVK_F5), flags: [.command, .shift], characters: "\u{F708}")?.display == "⇧⌘F5")
    #expect(HotkeyCombo(keyCode: UInt16(kVK_Space), flags: [.control], characters: " ")?.display == "⌃Space")
}

@Test @MainActor func ignoresCapsLockAndFunctionFlags() {
    let c = HotkeyCombo(keyCode: UInt16(kVK_ANSI_S), flags: [.command, .capsLock, .function], characters: "s")
    #expect(c?.modifiers == UInt32(cmdKey))
    #expect(c?.display == "⌘S")
}

@Test @MainActor func labelIgnoresNonLatinKeyboardLayout() {
    // Recorded with the Russian layout: the S key types "ы", but the label should say S.
    #expect(HotkeyCombo(keyCode: UInt16(kVK_ANSI_S), flags: [.command, .shift], characters: "ы")?.display == "⇧⌘S")
}

@Test @MainActor func storedComboIsRelabeled() {
    #expect(HotkeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: UInt32(shiftKey | cmdKey)).display == "⇧⌘S")
    #expect(HotkeyCombo(keyCode: HotkeyCombo.default.keyCode, modifiers: HotkeyCombo.default.modifiers) == .default)
}
