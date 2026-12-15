import AppKit
import IPadSwitchCore

/// Public CoreGraphics side of Sidecar: find the display, un-mirror it, place it.
enum SidecarScreen {
    /// shortcut: matched by the name macOS 27.3 reports ("Sidecar Display (AirPlay)"); if Apple renames it, placement and force-extend stop working (switching still works).
    static func displayID() -> CGDirectDisplayID? {
        NSScreen.screens.first { $0.localizedName.localizedCaseInsensitiveContains("Sidecar") }
            .flatMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
    }

    static func currentPlacement() -> Placement? {
        guard let id = displayID() else { return nil }
        return Placement(current: CGDisplayBounds(id), main: CGDisplayBounds(CGMainDisplayID()))
    }

    /// Turns mirroring off (if the iPad came up as a mirror) and moves it to `placement`.
    /// Returns an error message, or nil on success / nothing to do.
    @discardableResult
    static func arrange(_ placement: Placement) -> String? {
        guard let id = displayID() else { return nil }
        let main = CGMainDisplayID()
        let mirrored = CGDisplayMirrorsDisplay(id) != kCGNullDirectDisplay || CGDisplayMirrorsDisplay(main) == id
        let bounds = CGDisplayBounds(id)
        let target = placement.origin(main: CGDisplayBounds(main), side: bounds.size)
        guard mirrored || bounds.origin != target else { return nil }

        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success else { return "Could not change display arrangement." }
        if mirrored {
            CGConfigureDisplayMirrorOfDisplay(config, id, kCGNullDirectDisplay)
            CGConfigureDisplayMirrorOfDisplay(config, main, kCGNullDirectDisplay)
        }
        CGConfigureDisplayOrigin(config, id, Int32(target.x), Int32(target.y))
        guard CGCompleteDisplayConfiguration(config, .permanently) == .success else {
            CGCancelDisplayConfiguration(config)
            return "Could not change display arrangement."
        }
        return nil
    }
}
