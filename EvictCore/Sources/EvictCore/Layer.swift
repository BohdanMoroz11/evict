/// One kind of pressure. Implementations live in the app and talk to iOS.
public protocol Layer: Sendable {
    var kind: LayerKind { get }
    /// Registers these actions with the system, replacing any it registered before.
    func arm(_ actions: [ScheduledAction]) async throws
    /// Removes everything this layer registered.
    func disarm() async throws
}

/// Hands a timeline to the layers. A layer that fails never stops the others.
public struct Escalation: Sendable {
    public let layers: [any Layer]

    public init(layers: [any Layer]) { self.layers = layers }

    /// Returns the layers that failed, with their errors.
    @discardableResult
    public func arm(_ timeline: [ScheduledAction]) async -> [LayerKind: any Error] {
        await each { layer in
            try await layer.arm(timeline.filter { $0.layer == layer.kind })
        }
    }

    @discardableResult
    public func disarm() async -> [LayerKind: any Error] {
        await each { try await $0.disarm() }
    }

    private func each(_ body: (any Layer) async throws -> Void) async -> [LayerKind: any Error] {
        var failures: [LayerKind: any Error] = [:]
        for layer in layers {
            do { try await body(layer) } catch { failures[layer.kind] = error }
        }
        return failures
    }
}
