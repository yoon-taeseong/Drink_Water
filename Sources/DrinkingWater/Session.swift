import Foundation
import Observation

@MainActor
@Observable
final class Session {
    enum Target: Equatable {
        case water
        case cup(Cup)
    }

    enum Place { case window, menuBar }

    let store: Store
    private(set) var today: Date
    private var pastDay: Date?
    var target = Target.water
    var place = Place.window
    var wantsCup = false

    init(store: Store, today: Date = .now) {
        self.store = store
        self.today = today
    }

    var day: Date { pastDay ?? today }
    var isToday: Bool { pastDay == nil }
    var step: Store.Step { store.step(on: today) }

    func show(_ day: Date) {
        pastDay = Days.key(day) == Days.key(today) ? nil : day
    }

    func update(today: Date) {
        let day = pastDay
        self.today = today
        if let day { show(day) }
    }

    func canSave(_ weight: Double) -> Bool {
        target != .water || store.water(fromTotal: weight) != nil
    }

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
