import Testing
@testable import IPadSwitchCore

/// Scripted backend: `connectFailures` makes the first N connect calls throw,
/// `devicesAppearAfter` hides the iPad for the first N device queries.
actor FakeBackend: DisplayBackend {
    var deviceList: [Device]
    var connected: Set<String> = []
    var connectFailures: Int
    var devicesAppearAfter: Int
    var deviceQueries = 0
    var connectCalls = 0
    var disconnectCalls = 0

    init(devices: [Device] = [Device(id: "ipad-1", name: "iPad")], connected: Set<String> = [],
         connectFailures: Int = 0, devicesAppearAfter: Int = 0) {
        self.deviceList = devices
        self.connected = connected
        self.connectFailures = connectFailures
        self.devicesAppearAfter = devicesAppearAfter
    }

    func devices() async -> [Device] {
        deviceQueries += 1
        return deviceQueries > devicesAppearAfter ? deviceList : []
    }
    func connectedDeviceIDs() async -> Set<String> { connected }
    func connect(_ id: String) async throws {
        connectCalls += 1
        if connectFailures > 0 { connectFailures -= 1; throw BackendError.failed("boom") }
        connected.insert(id)
    }
    func disconnect(_ id: String) async throws {
        disconnectCalls += 1
        connected.remove(id)
    }
}

private func reconciler(_ b: FakeBackend, attempts: Int = 4) -> Reconciler {
    Reconciler(backend: b, retryDelays: Array(repeating: .zero, count: attempts - 1), sleep: { _ in })
}

@Test func sidecarConnectsWhenDisconnected() async {
    let b = FakeBackend()
    let out = await reconciler(b).apply(.sidecar, preferredID: nil)
    #expect(out == .done(deviceID: "ipad-1"))
    #expect(await b.connected == ["ipad-1"])
}

@Test func sidecarIsIdempotentWhenAlreadyConnected() async {
    let b = FakeBackend(connected: ["ipad-1"])
    let out = await reconciler(b).apply(.sidecar, preferredID: "ipad-1")
    #expect(out == .done(deviceID: "ipad-1"))
    #expect(await b.connectCalls == 0)
}

@Test func sidecarRetriesThenSucceeds() async {
    let b = FakeBackend(connectFailures: 2)
    let out = await reconciler(b).apply(.sidecar, preferredID: nil)
    #expect(out == .done(deviceID: "ipad-1"))
    #expect(await b.connectCalls == 3)
}

@Test func sidecarGivesUpAfterCappedRetries() async {
    let b = FakeBackend(connectFailures: 100)
    let out = await reconciler(b, attempts: 4).apply(.sidecar, preferredID: nil)
    #expect(out == .failed("boom"))
    #expect(await b.connectCalls == 4)
}

@Test func sidecarWaitsForIPadToAppearAfterWake() async {
    let b = FakeBackend(devicesAppearAfter: 2)
    let out = await reconciler(b).apply(.sidecar, preferredID: "ipad-1")
    #expect(out == .done(deviceID: "ipad-1"))
}

@Test func sidecarDoesNotGrabAnotherDeviceWhenPreferredIsMissing() async {
    let b = FakeBackend(devices: [Device(id: "other", name: "Other iPad")])
    let out = await reconciler(b).apply(.sidecar, preferredID: "ipad-1")
    #expect(out == .failed(Reconciler.notFoundMessage))
    #expect(await b.connectCalls == 0)
}

@Test func universalControlDisconnectsSidecar() async {
    let b = FakeBackend(connected: ["ipad-1"])
    let out = await reconciler(b).apply(.universalControl, preferredID: "ipad-1")
    #expect(out == .done(deviceID: "ipad-1"))
    #expect(await b.connected.isEmpty)
}

@Test func universalControlIsNoOpWhenNothingConnected() async {
    let b = FakeBackend(devices: [])
    let out = await reconciler(b).apply(.universalControl, preferredID: nil)
    #expect(out == .done(deviceID: nil))
    #expect(await b.disconnectCalls == 0)
}

@Test func backoffDelaysAreUsedInOrder() async {
    let b = FakeBackend(connectFailures: 100)
    let recorder = DelayRecorder()
    let r = Reconciler(backend: b, retryDelays: [.seconds(1), .seconds(2)], sleep: { await recorder.add($0) })
    _ = await r.apply(.sidecar, preferredID: nil)
    #expect(await recorder.delays == [.seconds(1), .seconds(2)])
}

actor DelayRecorder {
    var delays: [Duration] = []
    func add(_ d: Duration) { delays.append(d) }
}
