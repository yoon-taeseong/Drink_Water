import AppKit
import Testing
@testable import DrinkingWater

@MainActor
struct MenuBarTests {
    private func icon(_ share: Double) -> [[Bool]] {
        let side = 180
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        MenuBarIcon.image(share: share).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.current = nil
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<side).map { y in (0..<side).map { pixels[(y * side + $0) * 4 + 3] > 128 } }
    }

    private func surface(_ share: Double) -> Double { Double(icon(share).firstIndex { $0[90] }!) / 10 }

    @Test func iconFillsWithShare() {
        let image = MenuBarIcon.image(share: 0.5)
        #expect(image.isTemplate && image.size == NSSize(width: 18, height: 18))
        #expect(surface(0) > 15)
        #expect(abs(surface(0.01) - 12.45) < 0.15)
        #expect(abs(surface(0.5) - 9.225) < 0.15)
        #expect(abs(surface(0.9995) - 4.4) < 0.15)
    }

    @Test func goldfishAppearsOnlyAtGoal() {
        #expect(icon(1_999.0 / 2_000)[92][105])
        #expect(!icon(1)[92][105])
        #expect(icon(1) == icon(3))
    }

    @Test func percentRoundsDown() {
        let store = Store(defaults: UserDefaults(suiteName: FileManager.default.temporaryDirectory.appending(path: "DrinkingWaterTests-\(UUID())").path)!)
        #expect(store.percent(on: .now) == nil)
        store.setGoal(2_000)
        #expect(store.percent(on: .now) == 0)
        store.add(ml: 580)
        #expect(store.percent(on: .now) == 29)
        store.add(ml: 1_419)
        #expect(store.percent(on: .now) == 99)
        store.add(ml: 1)
        #expect(store.percent(on: .now) == 100)
        store.add(ml: 500)
        #expect(store.percent(on: .now) == 100)
    }

    private func strip(_ total: Int, _ goal: Int?) -> [Int] {
        let renderer = DotRenderer(pitch: Style.popoverDotPitch)
        _ = renderer.frame(
            .strip(day: "2026-12-26", total: total, goal: goal), weight: 0, size: CGSize(width: 272, height: 48), scale: 1, palette: .color, at: .now, still: true
        )
        #expect(renderer.columns == 66 && renderer.rows == 10)
        let pixels = renderer.small.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<66).map { x in (0..<10).filter { pixels[($0 * 66 + x) * 4 + 3] > 230 }.count }
    }

    @Test func stripLeavesEndEmptyUntilGoal() {
        let short = strip(1_999, 2_000), half = strip(1_000, 2_000)
        #expect(short[..<62].allSatisfy { $0 == 10 } && short[64...].allSatisfy { $0 == 0 })
        #expect(half[..<32].allSatisfy { $0 == 10 } && half[34...].allSatisfy { $0 == 0 })
        #expect(strip(2_000, 2_000).allSatisfy { $0 == 10 })
        #expect(strip(2_500, 2_000).allSatisfy { $0 == 10 })
        #expect(strip(0, 2_000).allSatisfy { $0 == 0 })
        #expect(strip(1_000, nil).allSatisfy { $0 == 0 })
        #expect(Tank.front(level: Tank.level(1_999.0 / 2_000), columns: 66, isFull: false) == 63)
    }
}
