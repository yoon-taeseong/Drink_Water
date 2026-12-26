import Foundation
import Observation

/// 날짜 계산은 모두 이 달력으로 한다. 달력은 늘 일요일부터 시작한다.
enum Days {
    /// 앱이 고른 언어(맥의 언어)를 따른다. 한국어가 아니면 영어다.
    static let isKorean = Bundle.main.preferredLocalizations.first == "ko"
    static let locale = Locale(identifier: isKorean ? "ko_KR" : "en_US")

    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.firstWeekday = 1
        return calendar
    }

    /// "2026-12-25". 시간대가 바뀌어도 목표가 다른 날로 옮겨 가지 않게 글자로 저장한다.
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
    /// `CupColor`와 `CupIcon`의 id
    var color: String
    var icon: String
    /// 빈 컵의 무게(g)
    var weight: Double

    /// "유리컵"이, "텀블러"가. 받침에 맞는 조사. 숫자는 읽는 소리(이, 사, 오, 구)를 따른다. 영어에서는 쓰지 않는다.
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

    /// 그날부터 적용하는 하루 목표
    struct Goal: Codable, Equatable {
        let day: String
        let ml: Int
    }

    /// 이보다 적으면 잘못 잰 것으로 본다.
    static let minWater = 15.0
    static let goalRange = 100...9_900

    private let defaults: UserDefaults
    private(set) var entries: [Entry]
    private(set) var cups: [Cup]
    private(set) var goals: [Goal]
    private var selectedID: String?
    /// 첫 실행 안내에서 하루 목표를 건너뛰었다.
    private(set) var skippedGoal: Bool
    /// 저장된 값을 읽지 못했다. 덮어써서 잃지 않도록 이때는 아무것도 저장하지 않는다.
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

        // 첫 버전은 컵 무게 하나만 저장했다. 첫 컵으로 옮기고, 예전 값은 그대로 둔다.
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

    /// 새 컵이면 더하고 고른다. 있던 컵이면 고친다.
    func save(_ cup: Cup) {
        if let index = cups.firstIndex(where: { $0.id == cup.id }) {
            cups[index] = cup
        } else {
            cups.append(cup)
            select(cup)
        }
        write(cups, "cups")
    }

    /// 고른 컵을 지우면 첫 컵이 골라진다. 기록은 컵과 이어져 있지 않아 그대로 남는다.
    func remove(_ cup: Cup) {
        cups.removeAll { $0.id == cup.id }
        write(cups, "cups")
    }

    /// 컵도 기록도 없는 첫 실행. 컵을 모두 지웠어도 기록이 있으면 아니다.
    var isNew: Bool { cups.isEmpty && entries.isEmpty }

    // MARK: 첫 실행 안내

    enum Step { case cup, goal, water, done }

    /// 지금 안내할 것. 따로 저장하지 않고 저장된 값으로 계산해서, 도중에 앱을 꺼도 하던 곳에서 이어진다.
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

    /// 떠온 물(ml). 컵이 없거나 물이 너무 적으면 nil.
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

    /// 화면에 보이는 합계와 목표를 채웠는지의 판단이 어긋나지 않게 반올림한 값 하나만 쓴다.
    func total(on day: Date, adding extra: Double = 0) -> Int {
        Int(entries(on: day).reduce(extra) { $0 + $1.ml }.rounded())
    }

    /// 달력에서 볼 수 있는 달: 기록이 시작된 달부터 이번 달까지
    func months(until today: Date) -> ClosedRange<Date> {
        let last = Days.month(today)
        return min(entries.map(\.date).min().map(Days.month) ?? last, last)...last
    }

    // MARK: 하루 목표

    /// 그날의 목표(ml). 정하기 전이면 nil.
    func goal(on day: Date) -> Int? {
        let key = Days.key(day)
        return goals.filter { $0.day <= key }.max { $0.day < $1.day }?.ml
    }

    /// 그날부터 적용한다. 범위를 벗어난 값은 저장하지 않는다.
    func setGoal(_ ml: Int, from day: Date = .now) {
        guard Self.goalRange.contains(ml) else { return }
        let key = Days.key(day)
        goals.removeAll { $0.day == key }
        goals.append(Goal(day: key, ml: ml))
        write(goals, "goals")
    }

    /// 목표를 채운 만큼. 1이면 다 채웠고, 목표가 없으면 0이다.
    func share(on day: Date) -> Double {
        goal(on: day).map { Double(total(on: day)) / Double($0) } ?? 0
    }

    /// 목표를 채운 %. 1ml라도 모자라면 100이 되지 않게 내린다. 목표가 없으면 nil.
    func percent(on day: Date) -> Int? {
        goal(on: day).map { min(100, total(on: day) * 100 / $0) }
    }
}
