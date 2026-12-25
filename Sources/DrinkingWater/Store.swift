import Foundation
import Observation

@MainActor
@Observable
final class Store {
    struct Entry: Codable, Equatable {
        let date: Date
        let ml: Double
    }

    /// 이보다 적으면 잘못 잰 것으로 본다.
    static let minWater = 15.0

    private let defaults: UserDefaults

    var cupWeight: Double? {
        didSet { defaults.set(cupWeight, forKey: "cupWeight") }
    }
    private(set) var entries: [Entry]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cupWeight = defaults.object(forKey: "cupWeight") as? Double
        entries = defaults.data(forKey: "entries")
            .flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    /// 떠온 물(ml). 컵이 없거나 물이 너무 적으면 nil.
    func water(fromTotal weight: Double) -> Double? {
        guard let cupWeight, weight - cupWeight >= Self.minWater else { return nil }
        return weight - cupWeight
    }

    func add(ml: Double, at date: Date = .now) {
        entries.append(Entry(date: date, ml: ml))
        defaults.set(try? JSONEncoder().encode(entries), forKey: "entries")
    }

    func entries(on day: Date) -> [Entry] {
        entries.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }
}
