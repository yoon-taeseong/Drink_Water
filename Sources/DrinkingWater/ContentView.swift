import SwiftUI

struct ContentView: View {
    private enum Target { case cup, water }

    @State private var store = Store()
    @State private var scale = ScaleModel()
    @State private var target = Target.water
    @State private var today = Date.now
    @State private var keyMonitor: Any?

    var body: some View {
        Group {
            if let phase = scale.weighing?.phase {
                measuring(phase)
            } else {
                home
            }
        }
        .padding(32)
        .frame(width: 420, height: 480)
        .onAppear {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                MainActor.assumeIsolated { handle(event) } ? nil : event
            }
        }
        .onDisappear {
            scale.cancel()
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = .now
        }
    }

    // MARK: 첫 화면

    private var home: some View {
        let entries = store.entries(on: today)
        return VStack(spacing: 20) {
            VStack(spacing: 4) {
                Text("오늘 마신 물").foregroundStyle(.secondary)
                Text("\(Int(entries.reduce(0) { $0 + $1.ml }.rounded()))ml")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(.blue)
            }

            if scale.trackpadMissing {
                Text("내장 트랙패드를 찾지 못했습니다.").foregroundStyle(.red)
            }

            if let cup = store.cupWeight {
                Button("물 떠왔어요 (Space)") { start(.water) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.space, modifiers: [])
                Button("컵 다시 등록 (현재 \(Int(cup.rounded()))g)") { start(.cup) }
                    .buttonStyle(.link)
            } else {
                Text("먼저 빈 컵의 무게를 등록하세요.")
                Button("컵 등록 (Space)") { start(.cup) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.space, modifiers: [])
            }

            if entries.isEmpty {
                Text("오늘 기록이 없습니다.").foregroundStyle(.secondary).frame(maxHeight: .infinity)
            } else {
                List(Array(entries.enumerated().reversed()), id: \.offset) { _, entry in
                    HStack {
                        Text(entry.date, format: .dateTime.hour().minute())
                        Spacer()
                        Text("\(Int(entry.ml.rounded()))ml").monospacedDigit()
                    }
                }
            }
        }
    }

    // MARK: 측정 화면. 컵 무게로 클릭이 눌릴 수 있어 버튼을 두지 않는다.

    private func measuring(_ phase: Weighing.Phase) -> some View {
        VStack(spacing: 20) {
            Text(target == .cup ? "컵 등록" : "물 측정").foregroundStyle(.secondary)
            Spacer()
            switch phase {
            case .finger:
                message("손가락 하나를 가볍게 대세요", "트랙패드를 비우고, 소리가 날 때까지 그대로 두세요.")
            case .cup:
                Text("\(Int(scale.liveWeight.rounded()))g")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                message(
                    target == .cup ? "빈 컵을 올리세요" : "물이 담긴 컵을 올리세요",
                    "손가락은 그대로 두고, 컵에서 손을 떼세요."
                )
            case .done(let weight):
                result(Double(weight))
            case .failed(.fingerLifted):
                message("손가락이 떨어졌습니다", "측정이 끝날 때까지 손가락을 대고 있어야 합니다.")
            case .failed(.timedOut):
                message("30초 안에 측정하지 못했습니다", "컵이 흔들리지 않게 놓고 다시 재 보세요.")
            }
            Spacer()
            Text(keyHint(phase)).font(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func result(_ weight: Double) -> some View {
        if target == .cup {
            message("컵 무게 \(Int(weight.rounded()))g", "이 무게로 등록할까요?")
        } else if let ml = store.water(fromTotal: weight) {
            message("\(Int(ml.rounded()))ml 추가", "전체 \(Int(weight.rounded()))g에서 컵 무게를 뺐습니다.")
        } else {
            message("물이 너무 적습니다", "다시 재거나, 컵이 바뀌었으면 컵을 다시 등록하세요.")
        }
    }

    private func message(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Text(title).font(.title2.bold())
            Text(detail).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private func keyHint(_ phase: Weighing.Phase) -> String {
        switch phase {
        case .finger, .cup: "Esc 취소 · 커서는 이 창 위에 두세요"
        case .done(let weight):
            canSave(Double(weight)) ? "Enter 저장 · Space 다시 재기 · Esc 취소" : "Space 다시 재기 · Esc 취소"
        case .failed: "Space 다시 재기 · Esc 취소"
        }
    }

    // MARK: 동작

    private func start(_ target: Target) {
        self.target = target
        scale.start()
    }

    private func canSave(_ weight: Double) -> Bool {
        target == .cup || store.water(fromTotal: weight) != nil
    }

    private func save(_ weight: Double) {
        if target == .cup {
            store.cupWeight = weight
        } else if let ml = store.water(fromTotal: weight) {
            today = .now
            store.add(ml: ml)
        }
        scale.cancel()
    }

    /// 측정 화면의 키 입력을 처리하고, 처리했으면 true를 돌려준다.
    private func handle(_ event: NSEvent) -> Bool {
        guard let phase = scale.weighing?.phase,
              event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if event.isARepeat { return true }
        switch (event.keyCode, phase) {
        case (53, _): // Esc
            scale.cancel()
        case (49, .done), (49, .failed): // Space
            scale.start()
        case (36, .done(let weight)), (76, .done(let weight)): // Return, Enter
            if canSave(Double(weight)) { save(Double(weight)) }
        default:
            break
        }
        return true
    }
}
