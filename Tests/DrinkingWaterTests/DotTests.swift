import AppKit
import Testing
@testable import DrinkingWater

enum NSImageCheck {
    /// 아이콘의 선이 실제로 그려지는지 본다.
    @MainActor static func draws(_ icon: CupIcon) -> Bool {
        let context = CGContext(
            data: nil, width: 24, height: 24, bitsPerComponent: 8, bytesPerRow: 96,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        icon.nsImage.draw(in: NSRect(x: 0, y: 0, width: 24, height: 24))
        NSGraphicsContext.current = nil
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        return (0..<576).filter { pixels[$0 * 4 + 3] > 128 }.count > 40
    }
}

@MainActor
struct DotTests {
    /// 최소 창(33줄), 기본 창(45줄), 큰 창
    @Test(arguments: [33, 45, 69, 120])
    func waterStopsBelowDigitTopUntilGoal(rows: Int) {
        let tank = Tank(rows: rows)
        for total in [1_999, 2_000] {
            let share = Double(total) / 2_000, isFull = total == 2_000
            let heights = (0..<4_000).map {
                tank.wave(Double($0 % 160), time: Double($0) * 0.13, level: Tank.level(share), full: isFull ? 1 : 0, isFull: isFull)
            }
            if isFull { #expect(heights.max()! <= tank.digitTop) } else { #expect(heights.min()! >= tank.digitTop + 3) }
        }
        #expect(tank.digitTop < Double(tank.goalRow))
        #expect(Tank.level(3) == Tank.level(1))
        #expect(tank.surface(level: Tank.level(0), full: 0) > Double(rows) + 1.5)
    }

    /// 숫자가 있는 자리에서 검은 점과 흰 점을 센다.
    private func digits(_ total: Int, _ goal: Int?, size: CGSize) -> (black: Int, white: Int, blue: Int) {
        let renderer = DotRenderer()
        _ = renderer.frame(
            .tank(day: "2026-12-25", total: total, goal: goal), weight: 0, size: size, scale: 1, palette: .color, at: .now, still: true
        )
        let pixels = renderer.small.data!.assumingMemoryBound(to: UInt8.self)
        var count = (black: 0, white: 0, blue: 0)
        for row in 0..<renderer.rows {
            for column in 0..<renderer.columns / 2 {
                let p = pixels + (row * renderer.columns + column) * 4
                guard p[3] > 200 else { continue }
                if p[0] < 60, p[2] < 60 { count.black += 1 } else if p[0] > 235, p[2] > 235 { count.white += 1 } else if p[2] > 150, p[0] < 90 { count.blue += 1 }
            }
        }
        return count
    }

    @Test(arguments: [CGSize(width: 788, height: 238), CGSize(width: 688, height: 178)])
    func digitsTurnAllWhiteExactlyAtGoal(size: CGSize) {
        let short = digits(1_999, 2_000, size: size), met = digits(2_000, 2_000, size: size), none = digits(2_000, nil, size: size)
        #expect(short.black > 20 && short.white > 100)
        #expect(met.black == 0 && met.white > short.white)
        #expect(none.black > 100 && none.white == 0 && none.blue == 0)
    }

    /// 바뀐 점만 다시 찍어도 처음부터 그린 그림과 같고, 물은 파랗다.
    @Test func stampsOnlyChangedDotsWithoutLeftovers() throws {
        func image(_ renderer: DotRenderer, _ total: Int) throws -> [UInt8] {
            let image = try #require(renderer.frame(
                .tank(day: "d", total: total, goal: 2_000), weight: 0, size: CGSize(width: 688, height: 178), scale: 1, palette: .color, at: .now, still: true
            ))
            return [UInt8](try #require(image.dataProvider?.data) as Data)
        }
        let used = DotRenderer()
        _ = try image(used, 2_000)
        let after = try image(used, 400), fresh = try image(DotRenderer(), 400)
        #expect(after == fresh)
        // 맨 아랫줄 왼쪽 점의 가운데. 값은 파랑, 초록, 빨강, 투명도 차례다.
        let pixel = fresh[((used.rows * 5 - 3) * used.columns * 5 + 2) * 4 ..< ((used.rows * 5 - 3) * used.columns * 5 + 3) * 4]
        #expect(pixel.first! > 140 && pixel.dropFirst(2).first! < 60 && pixel.last! == 255)
    }

    /// 물이 없으면 움직이는 것이 없으므로 그림을 새로 만들지 않고, 물이 생기면 새로 만든다.
    @Test func reusesImageWhileNothingMoves() {
        let renderer = DotRenderer(), start = Date(timeIntervalSinceReferenceDate: 0)
        func image(_ total: Int, _ palette: Palette = .color, at frame: Int) -> CGImage? {
            renderer.frame(
                .tank(day: "d", total: total, goal: 2_000), weight: 0, size: CGSize(width: 688, height: 178), scale: 1, palette: palette,
                at: start.addingTimeInterval(Double(frame) / 30), still: false
            )
        }
        for i in 0..<60 { _ = image(0, at: i) }
        let empty = image(0, at: 60)
        #expect(empty != nil && image(0, at: 61) === empty)
        let mono = image(0, .mono, at: 62)
        #expect(mono !== empty)
        #expect(image(400, .mono, at: 63) !== mono)
    }

    /// 창이 다른 모니터로 가면 그 색 공간으로 새로 그리고, 그대로 있으면 다시 만들지 않는다.
    @Test func followsColorSpaceOfScreen() {
        let renderer = DotRenderer(), other = CGColorSpace(name: CGColorSpace.displayP3)!
        func image(_ space: CGColorSpace?) -> CGImage? {
            renderer.frame(
                .tank(day: "d", total: 0, goal: 2_000), weight: 0, size: CGSize(width: 688, height: 178), scale: 1, space: space, palette: .color, at: .now,
                still: true
            )
        }
        let first = image(nil), moved = image(other)
        #expect(first?.colorSpace == CGColorSpace(name: CGColorSpace.sRGB) && moved?.colorSpace == other)
        #expect(image(other) === moved && image(nil) === moved)
    }

    /// 저장한 뒤 물이 차오르고, 다 차오른 다음에야 숫자가 모두 하얘진다.
    @Test func pourRisesOverTime() {
        let renderer = DotRenderer(), start = Date(timeIntervalSinceReferenceDate: 0)
        let scene = DotRenderer.Scene.tank(day: "d", total: 2_000, goal: 2_000), size = CGSize(width: 788, height: 238)
        func wet(at time: Double) -> Int {
            _ = renderer.frame(scene, weight: 0, size: size, scale: 1, palette: .color, at: start.addingTimeInterval(time), still: false)
            let pixels = renderer.small.data!.assumingMemoryBound(to: UInt8.self)
            return (0..<renderer.rows).filter { pixels[($0 * renderer.columns + renderer.columns - 1) * 4 + 2] > 150 }.count
        }
        renderer.startPour(on: "d", from: 0.2, was: 400, to: 1)
        let first = wet(at: 0)
        for i in 1..<30 { _ = wet(at: Double(i) / 30) }
        let middle = wet(at: 1)
        for i in 31..<120 { _ = wet(at: Double(i) / 30) }
        let last = wet(at: 4)
        #expect(first < middle && middle < last)
        #expect(last > renderer.rows * 85 / 100)
    }

    // MARK: 첫 실행

    /// 시연은 열 때마다 처음부터 시작하고 13초마다 되풀이한다. 설명은 그림과 같은 시각을 읽는다.
    @Test func demoStartsOverAndLoops() {
        let renderer = DotRenderer(), size = CGSize(width: 688, height: 178)
        var time = 0.0
        func play(_ scene: DotRenderer.Scene, for seconds: Double, still: Bool = false) -> String {
            for _ in 0..<Int((seconds * 10).rounded()) {
                time += 0.1
                _ = renderer.frame(scene, weight: 0, size: size, scale: 1, palette: .color, at: Date(timeIntervalSinceReferenceDate: time), still: still)
            }
            return renderer.demoLine
        }
        let demo = DotRenderer.Scene.demo(still: false)
        #expect(play(demo, for: 2) == "손가락 하나를 대고")
        #expect(play(demo, for: 1) == "그대로 둔 채 컵을 올리면")
        #expect(play(demo, for: 5) == "목표를 정하면 마신 만큼 어항에 물이 찹니다")
        #expect(play(demo, for: 5, still: true) == "목표를 정하면 마신 만큼 어항에 물이 찹니다") // 창이 뒤에 있는 동안 그 장면에 멈춘다
        #expect(play(demo, for: 6) == "손가락 하나를 대고")
        _ = play(demo, for: 5)
        _ = play(.mine(Cup(name: "유리컵", color: "sky", icon: "glass", weight: 0)), for: 0.1)
        #expect(play(demo, for: 1) == "손가락 하나를 대고")
        #expect(play(.demo(still: true), for: 0.1, still: true) == "컵 무게를 빼고 물만 셉니다")
    }
}
