import AppKit
import Observation
import OpenMultitouchSupport

/// 트랙패드 터치를 `Weighing`에 넘긴다. 측정 중에만 트랙패드를 읽는다.
@MainActor
@Observable
final class ScaleModel {
    /// 단계가 바뀔 때만 바뀐다. 터치마다 바뀌는 값은 화면 전체를 다시 그리지 않도록 관찰하지 않는다.
    private(set) var phase: Weighing.Phase?
    @ObservationIgnored private var weighing: Weighing?
    @ObservationIgnored private(set) var liveWeight: Float = 0
    private(set) var trackpadMissing = false

    @ObservationIgnored private var fingerID: Int32?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    private let manager = OMSManager.shared

    /// 장치 목록은 앱을 켤 때 한 번만 만들어진다. 켜 둔 채로는 결과가 바뀌지 않는다.
    private var trackpad: OMSDeviceInfo? {
        manager.availableDevices.first { $0.isBuiltIn && !$0.deviceName.contains("Touch Bar") }
    }

    /// 재지 않고 트랙패드가 있는지만 본다.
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

    /// 재는 동안의 키와 클릭. 처리했으면 true를 돌려준다. 앱 창과 메뉴 막대가 함께 쓴다.
    func handle(_ event: NSEvent, save: (Double) -> Void) -> Bool {
        // 컵 무게로 눌린 클릭을 모두 버린다.
        guard event.type == .keyDown else { return true }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if event.isARepeat { return true }
        switch (event.keyCode, phase) {
        case (53, _): // Esc
            cancel()
        case (49, .done), (49, .failed): // Space
            start()
        case (36, .done(let weight)), (76, .done(let weight)): // Return, Enter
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
        // 무게는 컵이 만든 터치(hovering 포함)에도 나뉘므로 모두 더한다. 손가락 id로는 접촉 여부만 본다.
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
