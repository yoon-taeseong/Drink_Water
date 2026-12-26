import Foundation
import Observation

enum Days {
    static let isKorean = Bundle.main.preferredLocalizations.first == "ko"
    static let locale = Locale(identifier: isKorean ? "ko_KR" : "en_US")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.firstWeekday = 1
        return calendar
    }

    static func key(_ day: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func month(_ day: Date) -> Date {
        calendar.dateInterval(of: .month, for: day)!.start
    }

    static func adding(_ value: Int, _ unit: Calendar.Component, to day: Date) -> Date {
        calendar.date(byAdding: unit, value: value, to: day)!
    }
}

struct Cup: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var color: String
    var icon: String
    var weight: Double

    var particle: String {
        let last = name.unicodeScalars.last?.value ?? 0, isHangul = (0xAC00...0xD7A3).contains(last)
        let endsInVowel = isHangul ? (last - 0xAC00) % 28 == 0 : name.last.map("2459".contains) ?? false
        return endsInVowel ? "가" : "이"
    }
}

@MainActor
@Observable
final class Store {
    struct Entry: Codable, Equatable {
        let date: Date
        let ml: Double
    }

    struct Goal: Codable, Equatable {
        let day: String
        let ml: Int
    }

    static let minWater = 15.0
    static let goalRange = 100...9_900

    private let defaults: UserDefaults
    private(set) var entries: [Entry]
    private(set) var cups: [Cup]
    private(set) var goals: [Goal]
    private var selectedID: String?
    private(set) var skippedGoal: Bool
    let unreadable: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var failed = false
        func load<T: Decodable>(_ key: String) -> [T]? {
            guard let object = defaults.object(forKey: key) else { return nil }
            if let data = object as? Data, let list = try? JSONDecoder().decode([T].self, from: data) { return list }
            failed = true
            return nil
        }
        entries = load("entries") ?? []
        goals = load("goals") ?? []
        let savedCups: [Cup]? = load("cups")
        cups = savedCups ?? []
        selectedID = defaults.string(forKey: "selectedCup")
        skippedGoal = defaults.bool(forKey: "goalSkipped")
        unreadable = failed

        if !failed, savedCups == nil, let weight = defaults.object(forKey: "cupWeight") as? Double {
            cups = [Cup(name: String(localized: "유리컵"), color: CupColor.initial(0), icon: CupIcon.all[0].id, weight: weight)]
            write(cups, "cups")
        }
    }

    private func write<T: Encodable>(_ list: [T], _ key: String) {
        guard !unreadable, let data = try? JSONEncoder().encode(list) else { return }
        defaults.set(data, forKey: key)
    }

    // MARK: 컵

    var cup: Cup? { cups.first { $0.id.uuidString == selectedID } ?? cups.first }

    func select(_ cup: Cup) {
        selectedID = cup.id.uuidString
        if !unreadable { defaults.set(selectedID, forKey: "selectedCup") }
    }

    func save(_ cup: Cup) {
        if let index = cups.firstIndex(where: { $0.id == cup.id }) {
            cups[index] = cup
        } else {
            cups.append(cup)
            select(cup)
        }
        write(cups, "cups")
    }

    func remove(_ cup: Cup) {
        cups.removeAll { $0.id == cup.id }
        write(cups, "cups")
    }

    var isNew: Bool { cups.isEmpty && entries.isEmpty }

    // MARK: 첫 실행 안내

    enum Step { case cup, goal, water, done }

    func step(on today: Date) -> Step {
        guard !unreadable, entries.isEmpty else { return .done }
        if cups.isEmpty { return .cup }
        return goal(on: today) == nil && !skippedGoal ? .goal : .water
    }

    func skipGoal() {
        guard !unreadable else { return }
        skippedGoal = true
        defaults.set(true, forKey: "goalSkipped")
    }

    // MARK: 기록

    func water(fromTotal weight: Double) -> Double? {
        guard let cup, weight - cup.weight >= Self.minWater else { return nil }
        return weight - cup.weight
    }

    func add(ml: Double, at date: Date = .now) {
        entries.append(Entry(date: date, ml: ml))
        write(entries, "entries")
    }

    func entries(on day: Date) -> [Entry] {
        let span = Days.calendar.dateInterval(of: .day, for: day)!
        return entries.filter { $0.date >= span.start && $0.date < span.end }
    }

    func total(on day: Date, adding extra: Double = 0) -> Int {
        Int(entries(on: day).reduce(extra) { $0 + $1.ml }.rounded())
    }

    func months(until today: Date) -> ClosedRange<Date> {
        let last = Days.month(today)
        return min(entries.map(\.date).min().map(Days.month) ?? last, last)...last
    }

    // MARK: 하루 목표

    func goal(on day: Date) -> Int? {
        let key = Days.key(day)
        return goals.filter { $0.day <= key }.max { $0.day < $1.day }?.ml
    }

    func setGoal(_ ml: Int, from day: Date = .now) {
        guard Self.goalRange.contains(ml) else { return }
        let key = Days.key(day)
        goals.removeAll { $0.day == key }
        goals.append(Goal(day: key, ml: ml))
        write(goals, "goals")
    }

    func share(on day: Date) -> Double {
        goal(on: day).map { Double(total(on: day)) / Double($0) } ?? 0
    }

    func percent(on day: Date) -> Int? {
        goal(on: day).map { min(100, total(on: day) * 100 / $0) }
    }
}
