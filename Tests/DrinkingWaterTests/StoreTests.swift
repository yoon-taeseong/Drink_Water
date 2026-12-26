import Foundation
import Testing
@testable import DrinkingWater

/// 시험마다 임시 폴더의 빈 저장소를 쓴다. 실제 앱의 저장소는 건드리지 않는다.
private func emptyDefaults() -> UserDefaults {
    UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "DrinkingWaterTests-\(UUID())").path)!
}

private func day(_ text: String, hour: Int = 12) -> Date {
    let p = text.split(separator: "-").map { Int($0)! }
    return Days.calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour))!
}

private func glass(_ weight: Double = 200, name: String = "유리컵") -> Cup {
    Cup(name: name, color: "sky", icon: "glass", weight: weight)
}

@MainActor
struct StoreTests {
    @Test func addsWaterAndSurvivesRestart() throws {
        let defaults = emptyDefaults()
        let store = Store(defaults: defaults)
        #expect(store.water(fromTotal: 700) == nil)
        store.save(glass())
        #expect(store.water(fromTotal: 214) == nil)

        store.add(ml: 300, at: day("2026-12-24", hour: 23))
        store.add(ml: try #require(store.water(fromTotal: 700)), at: day("2026-12-25", hour: 0))
        store.add(ml: try #require(store.water(fromTotal: 600)), at: day("2026-12-25"))

        let reopened = Store(defaults: defaults)
        #expect(reopened.cup?.weight == 200)
        #expect(reopened.entries(on: day("2026-12-25")).map(\.ml) == [500, 400])
        #expect(reopened.total(on: day("2026-12-24")) == 300)
    }

    // MARK: 첫 버전에서 옮기기

    @Test func movesOldCupWeightOnce() throws {
        let defaults = emptyDefaults()
        defaults.set(337.8036804199219, forKey: "cupWeight")
        let entries = [Store.Entry(date: day("2026-12-25"), ml: 216), Store.Entry(date: day("2026-12-25", hour: 13), ml: 210)]
        let saved = try JSONEncoder().encode(entries)
        defaults.set(saved, forKey: "entries")

        let first = Store(defaults: defaults)
        #expect(first.cups.map(\.weight) == [337.8036804199219])
        #expect(first.cup?.name == "유리컵")
        #expect(first.entries == entries)

        // 다시 열어도 늘지 않고, 고친 이름을 되돌리지 않는다.
        var renamed = try #require(first.cup)
        renamed.name = "내 컵"
        first.save(renamed)
        let second = Store(defaults: defaults)
        #expect(second.cups == [renamed])
        #expect(defaults.double(forKey: "cupWeight") == 337.8036804199219)
        #expect(defaults.data(forKey: "entries") == saved)
    }

    @Test(arguments: [("지브리 유리컵", "이"), ("텀블러", "가"), ("텀블러 1", "이"), ("컵 4", "가"), ("Mug", "이")])
    func cupNameTakesMatchingParticle(name: String, particle: String) {
        #expect(glass(name: name).subject == "\"\(name)\"\(particle)")
    }

    /// 마지막 컵까지 지워도 기록은 남고, 다시 열 때 예전 cupWeight에서 되살아나지 않는다.
    @Test func removedCupsStayRemoved() throws {
        let defaults = emptyDefaults()
        defaults.set(300.0, forKey: "cupWeight")
        let store = Store(defaults: defaults), old = try #require(store.cup), other = glass(name: "텀블러")
        store.add(ml: 250, at: day("2026-12-25"))
        store.save(other)
        #expect(store.cup == other)

        store.remove(other)
        #expect(store.cup == old)
        #expect(Store(defaults: defaults).cups == [old])

        store.remove(old)
        let reopened = Store(defaults: defaults)
        #expect(reopened.cups.isEmpty && !reopened.isNew)
        #expect(reopened.total(on: day("2026-12-25")) == 250)
        #expect(defaults.double(forKey: "cupWeight") == 300)
    }

    @Test(arguments: ["cups", "goals", "entries"])
    func neverOverwritesUnreadableData(key: String) {
        let defaults = emptyDefaults(), broken = Data("깨진 값".utf8)
        defaults.set(broken, forKey: key)
        defaults.set(300.0, forKey: "cupWeight")
        let store = Store(defaults: defaults)
        #expect(store.unreadable)
        store.save(glass())
        store.remove(glass())
        store.add(ml: 300)
        store.setGoal(2_000)
        store.skipGoal()
        #expect(store.step(on: .now) == .done) // 안내를 띄우지 않는다
        #expect(defaults.object(forKey: "goalSkipped") == nil)
        #expect(defaults.data(forKey: key) == broken)
        for other in ["cups", "goals", "entries"] where other != key { #expect(defaults.object(forKey: other) == nil) }
    }

    // MARK: 첫 실행

    /// 단계를 저장하지 않으므로, 저장된 값이 같으면 앱을 다시 열어도 같은 단계다.
    @Test func guideFollowsWhatIsSaved() {
        let today = day("2026-12-25"), defaults = emptyDefaults(), store = Store(defaults: defaults)
        func step() -> Store.Step {
            #expect(Store(defaults: defaults).step(on: today) == store.step(on: today))
            return store.step(on: today)
        }
        #expect(step() == .cup)
        store.save(glass())
        #expect(step() == .goal)
        store.setGoal(1_500, from: today)
        #expect(step() == .water)
        store.add(ml: 216, at: today)
        #expect(step() == .done)
        #expect(store.step(on: day("2026-12-26")) == .done)
        store.remove(store.cups[0]) // 컵을 다 지워도 기록이 있으면 다시 안내하지 않는다
        #expect(step() == .done)
    }

    @Test func skippedGoalSurvivesRestart() {
        let today = day("2026-12-25"), defaults = emptyDefaults(), store = Store(defaults: defaults)
        store.save(glass())
        store.skipGoal()
        #expect(store.step(on: today) == .water)
        #expect(Store(defaults: defaults).step(on: today) == .water)
        #expect(Store(defaults: defaults).goals.isEmpty)
    }

    // MARK: 컵

    @Test func remembersSelectedCup() {
        let defaults = emptyDefaults(), store = Store(defaults: defaults)
        let one = glass(200), two = glass(400, name: "텀블러")
        store.save(one)
        store.save(two)
        #expect(store.cup == two)
        #expect(store.water(fromTotal: 700) == 300)
        store.select(one)
        #expect(Store(defaults: defaults).cup == one)
        #expect(store.water(fromTotal: 700) == 500)
    }

    @Test func unknownColorAndIconStillLoad() {
        #expect(CupColor.find("없는 색").id == "sky")
        #expect(CupIcon.find("없는 그림").id == "glass")
        for icon in CupIcon.all { #expect(NSImageCheck.draws(icon), "\(icon.name)") }
    }

    // MARK: 하루 목표

    @Test func goalAppliesFromItsDay() {
        let defaults = emptyDefaults(), store = Store(defaults: defaults)
        #expect(store.goal(on: day("2026-12-25")) == nil)
        store.setGoal(2_000, from: day("2026-12-20"))
        store.setGoal(1_500, from: day("2026-12-25"))
        store.setGoal(1_800, from: day("2026-12-25", hour: 23)) // 같은 날 다시 바꾸기

        let reopened = Store(defaults: defaults)
        #expect(reopened.goals.count == 2)
        #expect(reopened.goal(on: day("2026-12-19")) == nil)
        #expect(reopened.goal(on: day("2026-12-20", hour: 0)) == 2_000)
        #expect(reopened.goal(on: day("2026-12-24", hour: 23)) == 2_000)
        #expect(reopened.goal(on: day("2026-12-25", hour: 0)) == 1_800)
        #expect(reopened.goal(on: day("2027-01-01")) == 1_800)
    }

    @Test(arguments: [(99, nil), (100, 100), (9_900, 9_900), (9_901, nil)] as [(Int, Int?)])
    func goalRange(ml: Int, saved: Int?) {
        let store = Store(defaults: emptyDefaults())
        store.setGoal(ml, from: day("2026-12-25"))
        #expect(store.goal(on: day("2026-12-25")) == saved)
    }

    /// 화면에 "2,000ml"로 보이면 목표도 채운 것이다.
    @Test func shareUsesTheShownTotal() {
        let store = Store(defaults: emptyDefaults()), today = day("2026-12-25")
        store.setGoal(2_000, from: today)
        store.add(ml: 1_999.4, at: today)
        #expect(store.share(on: today) < 1)
        store.add(ml: 0.2, at: today)
        #expect(store.total(on: today) == 2_000)
        #expect(store.share(on: today) == 1)
    }

    // MARK: 달력

    @Test func calendarRunsFromFirstRecordToThisMonth() {
        let store = Store(defaults: emptyDefaults()), today = day("2026-12-25")
        #expect(store.months(until: today) == day("2026-12-01", hour: 0)...day("2026-12-01", hour: 0))
        store.add(ml: 300, at: day("2026-12-03"))
        store.add(ml: 300, at: day("2025-11-10"))
        #expect(store.months(until: today) == day("2025-11-01", hour: 0)...day("2026-12-01", hour: 0))
        // 맥의 시계가 뒤로 가 기록이 미래에 있어도 범위가 뒤집히지 않는다.
        #expect(store.months(until: day("2025-01-15")) == day("2025-01-01", hour: 0)...day("2025-01-01", hour: 0))
    }

    @Test func monthGridStartsOnSunday() {
        let december = Days.weeks(of: day("2026-12-25"))
        #expect(december.count == 5)
        #expect(december[0].prefix(3).map { $0.map(Days.key) } == [nil, nil, "2026-12-01"])
        #expect(december.flatMap { $0 }.compactMap { $0 }.count == 31)
        #expect(Days.weeks(of: day("2026-08-10")).count == 6)
        #expect(Days.weeks(of: day("2026-02-10")).count == 4)
    }
}

@MainActor
struct SessionTests {
    @Test func weighingOnPastDaySavesToToday() throws {
        let store = Store(defaults: emptyDefaults()), today = day("2026-12-25")
        store.save(glass())
        let session = Session(store: store, today: today)
        session.show(day("2026-12-18"))
        #expect(!session.isToday)

        #expect(!session.canSave(214))
        session.save(214, at: today) // 너무 적으면 저장하지 않고 보던 날에 남는다
        #expect(store.entries.isEmpty)
        #expect(!session.isToday)

        session.save(500, at: today)
        #expect(session.isToday)
        #expect(store.total(on: today) == 300)
        #expect(store.total(on: day("2026-12-18")) == 0)
    }

    @Test func savesToNewDayAfterMidnight() {
        let store = Store(defaults: emptyDefaults())
        store.save(glass())
        let session = Session(store: store, today: day("2026-12-25"))
        session.save(500, at: day("2026-12-26", hour: 0))
        #expect(Days.key(session.day) == "2026-12-26")
        #expect(store.total(on: day("2026-12-26")) == 300)

        session.show(day("2026-12-25"))
        session.update(today: day("2026-12-27"))
        #expect(Days.key(session.day) == "2026-12-25")
    }

    @Test func registersDraftCup() {
        let store = Store(defaults: emptyDefaults()), session = Session(store: store)
        session.target = .cup(glass(0, name: "텀블러"))
        #expect(session.canSave(40))
        session.save(412)
        #expect(store.cup?.name == "텀블러")
        #expect(store.cup?.weight == 412)
        #expect(store.entries.isEmpty)
    }
}
