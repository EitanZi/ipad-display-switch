import Foundation

public enum Mode: String, Sendable, CaseIterable {
    case universalControl
    case sidecar
}

public struct Device: Equatable, Sendable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

public enum BackendError: Error, Equatable, Sendable {
    case unsupported(String)
    case failed(String)

    public var message: String {
        switch self { case .unsupported(let m), .failed(let m): m }
    }
}

/// The fragile part (private Sidecar API) hides behind this protocol.
public protocol DisplayBackend: Sendable {
    func devices() async -> [Device]
    func connectedDeviceIDs() async -> Set<String>
    func connect(_ id: String) async throws
    func disconnect(_ id: String) async throws
}

public enum Outcome: Equatable, Sendable {
    case done(deviceID: String?)
    case failed(String)
}

/// Drives the backend to the desired mode. Idempotent, with capped retries.
public struct Reconciler: Sendable {
    public static let notFoundMessage = "iPad not found. Make sure it is awake, unlocked and near the Mac."
    /// Covers the iPad reappearing on the network after the Mac wakes.
    public static let defaultDelays: [Duration] = [.seconds(2), .seconds(4), .seconds(8), .seconds(15)]

    let backend: DisplayBackend
    let retryDelays: [Duration]
    let sleep: @Sendable (Duration) async -> Void

    public init(backend: DisplayBackend,
                retryDelays: [Duration] = Reconciler.defaultDelays,
                sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }) {
        self.backend = backend
        self.retryDelays = retryDelays
        self.sleep = sleep
    }

    public func apply(_ mode: Mode, preferredID: String?) async -> Outcome {
        var lastError = Self.notFoundMessage
        for attempt in 0...retryDelays.count {
            if attempt > 0 { await sleep(retryDelays[attempt - 1]) }
            if Task.isCancelled { return .failed("Cancelled") }
            switch await attemptOnce(mode, preferredID: preferredID) {
            case .success(let id): return .done(deviceID: id)
            case .failure(.unsupported(let m)): return .failed(m) // retrying will not help
            case .failure(.failed(let m)): lastError = m
            }
        }
        return .failed(lastError)
    }

    private func attemptOnce(_ mode: Mode, preferredID: String?) async -> Result<String?, BackendError> {
        do {
            let connected = await backend.connectedDeviceIDs()
            switch mode {
            case .universalControl:
                for id in connected { try await backend.disconnect(id) }
                return .success(connected.first ?? preferredID)
            case .sidecar:
                if let id = preferredID, connected.contains(id) { return .success(id) }
                let devices = await backend.devices()
                // Never grab a different iPad than the one the user chose.
                let target = preferredID.flatMap { p in devices.first { $0.id == p } } ?? (preferredID == nil ? devices.first : nil)
                guard let target else { return .failure(.failed(Self.notFoundMessage)) }
                if connected.contains(target.id) { return .success(target.id) }
                try await backend.connect(target.id)
                return .success(target.id)
            }
        } catch let e as BackendError {
            return .failure(e)
        } catch {
            return .failure(.failed(error.localizedDescription))
        }
    }
}
