import Testing
@testable import IPadSwitchCore

@Test func systemDropAfterWakeIsReconnected() {
    #expect(dropAction(inWakeWindow: true, keepAfterWake: true, iPadNearby: true) == .reconnect)
}

@Test func manualDisconnectIsRespected() {
    #expect(dropAction(inWakeWindow: false, keepAfterWake: true, iPadNearby: true) == .adoptUniversalControl)
}

@Test func iPadGoneIsAwaited() {
    #expect(dropAction(inWakeWindow: false, keepAfterWake: true, iPadNearby: false) == .waitForIPad)
}

@Test func keepOffNeverReconnects() {
    #expect(dropAction(inWakeWindow: true, keepAfterWake: false, iPadNearby: true) == .adoptUniversalControl)
}
