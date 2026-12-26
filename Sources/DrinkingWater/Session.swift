import Foundation
import Observation

/// 보고 있는 날과 재고 있는 것. 화면 없이 시험할 수 있게 따로 둔다.
@MainActor
@Observable
final class Session {
    enum Target: Equatable {
        case water
        /// 이름, 색상, 아이콘은 재기 전에 받아 둔다. 무게는 아직 없다.
        case cup(Cup)
    }

    enum Place { case window, menuBar }

    let store: Store
    private(set) var today: Date
    private var pastDay: Date?
    var target = Target.water
    /// 재고 있는 곳. 다른 쪽은 평소 화면을 그대로 보여 주고 키를 받지 않는다.
    var place = Place.window
    /// 메뉴 막대에서 컵 등록을 눌렀다. 앱 창이 뜨면 컵 정보를 연다.
    var wantsCup = false

    init(store: Store, today: Date = .now) {
        self.store = store
        self.today = today
    }

    var day: Date { pastDay ?? today }
    var isToday: Bool { pastDay == nil }
    /// 첫 실행 안내의 단계
    var step: Store.Step { store.step(on: today) }

    func show(_ day: Date) {
        pastDay = Days.key(day) == Days.key(today) ? nil : day
    }

    /// 자정이 지났을 때 부른다.
    func update(today: Date) {
        let day = pastDay
        self.today = today
        if let day { show(day) }
    }

    func canSave(_ weight: Double) -> Bool {
        target != .water || store.water(fromTotal: weight) != nil
    }

    /// 물은 어느 날을 보고 있었든 오늘 기록에 더하고, 오늘로 돌아온다.
    func save(_ weight: Double, at now: Date = .now) {
        switch target {
        case .cup(var cup):
            cup.weight = weight
            store.save(cup)
        case .water:
            guard let ml = store.water(fromTotal: weight) else { return }
            store.add(ml: ml, at: now)
            today = now
            pastDay = nil
        }
    }
}
