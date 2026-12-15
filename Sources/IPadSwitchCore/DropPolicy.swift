/// What to do when the Sidecar display disappears while Sidecar mode is chosen.
///
/// Verified on macOS 27.3: the system drops Sidecar ~8 s after the Mac wakes,
/// so drops inside the wake window are the system's doing and get reconnected.
/// Outside that window, a drop with the iPad still nearby means Eitan
/// disconnected on purpose (e.g. Control Center), so the app follows him.
public enum DropAction: Equatable, Sendable {
    case reconnect
    case adoptUniversalControl
    case waitForIPad
}

public func dropAction(inWakeWindow: Bool, keepAfterWake: Bool, iPadNearby: Bool) -> DropAction {
    guard keepAfterWake else { return .adoptUniversalControl }
    if inWakeWindow { return .reconnect }
    return iPadNearby ? .adoptUniversalControl : .waitForIPad
}
