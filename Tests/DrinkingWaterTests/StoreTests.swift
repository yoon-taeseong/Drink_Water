import Foundation
import Testing
@testable import DrinkingWater

@MainActor
struct StoreTests {
    private let defaults: UserDefaults

    init() {
        let suite = "DrinkingWaterTests"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func addsWaterAndSurvivesRestart() throws {
        let store = Store(defaults: defaults)
        #expect(store.water(fromTotal: 700) == nil)
        store.cupWeight = 200
        #expect(store.water(fromTotal: 214) == nil)

        let today = Date.now
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: today))
        store.add(ml: 300, at: yesterday)
        store.add(ml: try #require(store.water(fromTotal: 700)), at: today)
        store.add(ml: try #require(store.water(fromTotal: 600)), at: today)

        let reopened = Store(defaults: defaults)
        #expect(reopened.cupWeight == 200)
        #expect(reopened.entries(on: today).map(\.ml) == [500, 400])
        #expect(reopened.entries(on: yesterday).map(\.ml) == [300])
    }
}
