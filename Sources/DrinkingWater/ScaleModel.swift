import AppKit
import Observation
import OpenMultitouchSupport

@MainActor
@Observable
final class ScaleModel {
    private(set) var phase: Weighing.Phase?
    @ObservationIgnored private var weighing: Weighing?
    @ObservationIgnored private(set) var liveWeight: Float = 0
    private(set) var trackpadMissing = false

    @ObservationIgnored private var fingerID: Int32?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    private let manager = OMSManager.shared

    private var trackpad: OMSDeviceInfo? {
        manager.availableDevices.first { $0.isBuiltIn && !$0.deviceName.contains("Touch Bar") }
    }

    func checkTrackpad() { trackpadMissing = trackpad == nil }

    func start() {
        stop()
        guard let trackpad, manager.selectDevice(trackpad) else {
            trackpadMissing = true
            return
        }
        trackpadMissing = false
        fingerID = nil
        liveWeight = 0
        weighing = Weighing(at: now)
        phase = .finger

        let stream = manager.touchDataStream
        manager.startListening()
        tasks = [
            Task { [weak self] in
                for await touches in stream { self?.receive(touches) }
            },
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(100))
                    self?.step { $0.checkTimeout(at: $1) }
                }
            },
        ]
    }

    func cancel() {
        stop()
        weighing = nil
        phase = nil
    }

    func handle(_ event: NSEvent, save: (Double) -> Void) -> Bool {
        guard event.type == .keyDown else { return true }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if event.isARepeat { return true }
        switch (event.keyCode, phase) {
        case (53, _):
            cancel()
        case (49, .done), (49, .failed):
            start()
        case (36, .done(let weight)), (76, .done(let weight)):
            save(Double(weight))
        default:
            break
        }
        return true
    }

    private func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
        manager.stopListening()
    }

    private func receive(_ touches: [OMSTouchData]) {
        let total = touches.reduce(0) { $0 + $1.pressure }
        let active = touches.filter { $0.state == .making || $0.state == .touching }
        let hasFinger = active.contains { $0.id == fingerID }
        step { $0.update(pressure: hasFinger ? total : nil, at: $1) }
        if !hasFinger, weighing?.phase == .finger { fingerID = active.first?.id }
        if case .cup(let tare) = weighing?.phase {
            liveWeight = max(0, total - tare) * Weighing.calibration
        }
    }

    private func step(_ change: (inout Weighing, TimeInterval) -> Void) {
        guard var next = weighing else { return }
        let before = next.phase
        change(&next, now)
        weighing = next
        guard next.phase != before else { return }
        phase = next.phase
        switch next.phase {
        case .finger: break
        case .cup: NSSound(named: "Tink")?.play()
        case .done:
            NSSound(named: "Glass")?.play()
            stop()
        case .failed:
            NSSound(named: "Basso")?.play()
            stop()
        }
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
