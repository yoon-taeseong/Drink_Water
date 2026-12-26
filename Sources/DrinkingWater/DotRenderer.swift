import AppKit
import CoreText

/// 작은 그림(화소 하나가 점 하나)을 그린 뒤 점으로 옮긴다. 진한 화소일수록 점이 크다.
/// 움직임의 상태는 화면을 다시 그리게 하지 않도록 관찰 대상으로 만들지 않는다.
@MainActor
final class DotRenderer {
    enum Scene: Equatable {
        case blank
        case tank(day: String, total: Int, goal: Int?)
        /// 메뉴 막대의 가로 어항
        case strip(day: String, total: Int, goal: Int?)
        case finger
        /// 재는 중. 무게는 매번 바뀌므로 `frame`에 따로 넘긴다. empty는 빈 컵 무게로, 컵을 등록할 때는 없다.
        case cup(empty: Double?)
        case result(String, water: Double)
        case failed
    }

    private struct Pour { let day: String, from: Double, to: Double, was: Int; var time = 0.0 }
    private struct Drop { let x: Double; var y: Double, speed: Double }

    private(set) var columns = 0
    private(set) var rows = 0
    private(set) var small: CGContext!
    private var output: CGContext!
    /// 마지막으로 내보낸 그림
    private var image: CGImage?
    private var masks: [[UInt32]] = []
    private var side = 0
    /// 점마다 지금 크기. 목표 크기로 부드럽게 따라간다.
    private var sizes: [Double] = []
    /// 점마다 마지막으로 찍은 색과 크기. 그대로인 점은 다시 찍지 않는다.
    private var stamped: [UInt32] = []
    private var space = CGColorSpace(name: CGColorSpace.sRGB)!
    /// 점 사이의 간격(pt)
    let pitch: CGFloat

    init(pitch: CGFloat = Style.dotPitch) { self.pitch = pitch }

    /// 양 끝에 한 칸씩 남기고 들어가는 점의 수
    func count(_ length: CGFloat) -> Int { Int((length - pitch * 2) / pitch) }

    private var clock = 0.0
    private var lastDate: Date?
    private var scene = Scene.blank
    private var water = Tank.level(0)
    private var full = 0.0
    private var pour: Pour?
    private var rain: [Drop] = []
    private var glass: Double?

    /// 저장하거나 목표를 바꾼 뒤 물이 from에서 지금까지 차오르게 한다.
    func startPour(on day: String, from share: Double, was total: Int, to newShare: Double) {
        pour = Pour(day: day, from: Tank.level(share), to: Tank.level(newShare), was: total)
        water = Tank.level(share)
        rain = []
    }

    /// 지금 모습을 그린다. still이면 움직이지 않는 한 장면이다.
    /// space는 창이 놓인 화면의 색 공간이다. 다르면 맥이 그림을 매번 변환하느라 CPU를 훨씬 더 쓴다.
    func frame(
        _ scene: Scene, weight: Double, size: CGSize, scale: CGFloat, space: CGColorSpace? = nil, palette: Palette, at date: Date, still: Bool
    ) -> CGImage? {
        prepare(columns: count(size.width), rows: count(size.height), side: Int(pitch * scale), space: space ?? self.space)
        guard columns > 0, rows > 0 else { return nil }
        let step = still ? 0 : min(0.1, max(0, date.timeIntervalSince(lastDate ?? date)))
        lastDate = date
        clock += step
        change(to: scene)

        small.clear(CGRect(x: 0, y: 0, width: columns, height: rows))
        var goalLine: (row: Int, from: Double)?
        switch scene {
        case .blank: break
        case .tank(_, let total, let goal): goalLine = drawTank(total, goal, palette, step, still)
        case .strip(_, let total, let goal): drawStrip(total, goal, palette, step, still)
        case .finger: drawFinger(palette, still)
        case .failed: drawCross(palette)
        case .cup(let empty):
            let added = empty.map { max(0, weight - $0) } ?? 0
            drawMeter(grams(weight), added, palette, step, still)
        case .result(let text, let added): drawMeter(text, added, palette, step, still)
        }
        // 화면이 다시 그려졌을 뿐 시간이 흐르지 않았으면 점 크기를 그대로 둔다.
        // 바뀐 점이 없으면 같은 그림을 돌려준다. 새 그림을 넘기면 내용이 같아도 화면이 다시 복사한다.
        if compose(palette, goalLine, follow: still ? 1 : 1 - pow(0.5, step * 60)) { image = output.makeImage() }
        return image
    }

    private func change(to next: Scene) {
        guard next != scene else { return }
        defer { scene = next }
        glass = nil
        switch next {
        case .tank(let day, let total, let goal), .strip(let day, let total, let goal):
            if pour?.day != day { settle(total, goal) }
        default: pour = nil
        }
    }

    /// 움직임 없이 바로 그날의 물 높이로 맞춘다.
    private func settle(_ total: Int, _ goal: Int?) {
        water = Tank.level(goal.map { Double(total) / Double($0) } ?? 0)
        full = 1
        pour = nil
        rain = []
    }

    private func prepare(columns: Int, rows: Int, side: Int, space: CGColorSpace) {
        guard columns != self.columns || rows != self.rows || side != self.side || space != self.space else { return }
        (self.columns, self.rows, self.side, self.space) = (columns, rows, side, space)
        guard columns > 0, rows > 0, side > 0 else { return }
        func context(_ width: Int, _ height: Int, _ format: UInt32) -> CGContext {
            CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: format)!
        }
        small = context(columns, rows, CGImageAlphaInfo.premultipliedLast.rawValue)
        small.translateBy(x: 0, y: CGFloat(rows)) // 위가 0이 되게 뒤집는다
        small.scaleBy(x: 1, y: -1)
        small.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        output = context(columns * side, rows * side, CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        sizes = Array(repeating: 0, count: columns * rows)
        stamped = Array(repeating: .max, count: columns * rows)
        // 크기가 다른 동그란 점 33개를 미리 만들어 두고 찍는다.
        masks = (0...32).map { step in
            let radius = Double(side) * (0.2 + 0.27 * Double(step) / 32), middle = Double(side) / 2
            return (0..<side * side).map { i in
                let x = Double(i % side) + 0.5 - middle, y = Double(i / side) + 0.5 - middle
                return UInt32(255 * min(1, max(0, radius + 0.5 - (x * x + y * y).squareRoot())))
            }
        }
    }

    // MARK: 어항

    /// 차오르는 물을 step만큼 옮기고, 목표까지 다 찼는지 돌려준다. rise는 차오르는 데 걸리는 시간(초)이다.
    private func fill(_ total: Int, _ goal: Int?, _ step: Double, _ still: Bool, rise: Double) -> Bool {
        if still { settle(total, goal) }
        if var p = pour {
            p.time += step
            water = p.from + (p.to - p.from) * ease((p.time - 0.45) / rise)
            pour = p.time > rise + 0.9 ? nil : p
        }
        return goal.map { total >= $0 } ?? false && water >= Tank.goal - 0.5
    }

    private static let goldfish = ["....oo...", "f..oooo..", "ffoooooeo", "ffooooooo", "f..bbbb..", "....f.f.."]

    /// 왼쪽부터 물이 찬다. 금붕어는 물 앞쪽에서 조금씩 움직이기만 하고 돌지 않는다.
    private func drawStrip(_ total: Int, _ goal: Int?, _ palette: Palette, _ step: Double, _ still: Bool) {
        let isFull = fill(total, goal, step, still, rise: 1.2), m = Double(rows), t = clock
        guard water > 0 else { return }
        let front = Tank.front(level: water, columns: Double(columns), isFull: isFull)
        small.setColor(palette.water.rgb)
        small.move(to: .zero)
        for y in 0...rows { small.addLine(to: CGPoint(x: front + (isFull ? 1 : sin(Double(y) * 0.8 + t * 2.4) * 0.8), y: Double(y))) }
        small.addLine(to: CGPoint(x: 0, y: m))
        small.fillPath()
        guard front > 13 else { return }
        let x = (front - 12 + sin(t * 0.7) * 1.4).rounded(), y = ((m - 6) / 2 + sin(t * 1.3) * 1.1).rounded()
        let fish = palette.fish.rgb, belly = fish + (SIMD3(repeating: 1) - fish) * 0.86
        for (row, dots) in Self.goldfish.enumerated() {
            for (column, dot) in dots.enumerated() {
                switch dot {
                case "o": small.setColor(fish)
                case "f": small.setColor(palette.fin.rgb)
                case "b": small.setColor(belly)
                case "e": small.setColor((palette.isMono ? palette.white : palette.text).rgb) // 흑백에서는 몸이 글자와 같은 색이다
                default: continue
                }
                small.fill(CGRect(x: x + Double(column), y: y + Double(row), width: 1, height: 1))
            }
        }
    }

    private func drawTank(_ total: Int, _ goal: Int?, _ palette: Palette, _ step: Double, _ still: Bool) -> (Int, Double)? {
        let tank = Tank(rows: rows), n = Double(columns), m = Double(rows), t = clock
        let isFull = fill(total, goal, step, still, rise: 1.7)
        full = isFull ? min(1, full + step / 0.6) : 0
        let level = water, risen = full
        func wave(_ x: Double) -> Double { tank.wave(x, time: t, level: level, full: risen, isFull: isFull) }

        let roll = pour.map { (was: $0.was, u: ($0.time - 0.5) / 0.7) } ?? (was: total, u: 1)
        func number(_ color: SIMD3<Double>, edge: Double = 0) -> Double {
            digits(ml(total), was: ml(roll.was), u: roll.u, baseline: tank.baseline, size: tank.fontSize, color: color, edge: edge)
        }
        let end = number(palette.text.rgb) + 3
        if water > 0 {
            let white = SIMD3<Double>(repeating: 1), top = tank.surface(level: water, full: full), depth = m - top
            small.saveGState()
            small.move(to: CGPoint(x: 0, y: m))
            for x in stride(from: 0, through: n + 1, by: 2) { small.addLine(to: CGPoint(x: x, y: wave(x))) }
            small.addLine(to: CGPoint(x: n + 1, y: m))
            small.closePath()
            small.clip()
            let color = palette.water.rgb, light = color + (white - color) * 0.12, dark = color * 0.88
            let gradient = CGGradient(
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colorComponents: [light.x, light.y, light.z, 1, dark.x, dark.y, dark.z, 1], locations: [0, 1], count: 2
            )!
            small.clear(CGRect(x: 0, y: 0, width: n, height: m))
            small.drawLinearGradient(
                gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: m), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            small.setColor(white, 0.75)
            for i in 0..<7 {
                let d = Double(i), k = (t * (0.09 + Double(i % 3) * 0.02) + d * 0.37).truncatingRemainder(dividingBy: 1)
                small.fill(CGRect(x: (n * (0.5 + d * 0.07) + sin(t + d)).rounded(), y: (m - k * depth).rounded(), width: 1, height: 1))
            }
            // 큰 물고기는 숫자 아래로, 작은 물고기는 숫자 오른쪽으로 다녀서 숫자에 가려지지 않는다.
            let fish = Fish(palette: palette), right = max(0.55, end / n)
            let school: [(k: Double, deep: Double, swim: Double, from: Double, left: Double)] = [
                (1, 0.5, 8, 1.4, 0.3), (0.6, 0.56, 6, 4, right), (0.5, 0.24, 7, 11, right),
            ]
            for f in school.prefix(isFull ? 3 : 1) {
                let L = min(m * 0.6, depth * 1.25) * f.k
                guard L >= 9 else { continue }
                let pose = Fish.Pose(time: t, swim: f.swim, from: f.from), middle = top + depth * f.deep
                let y = f.k < 1 ? middle : min(m - L * 0.4, max(middle, tank.baseline + 2 + L * 0.34))
                small.saveGState()
                small.translateBy(x: n * f.left + L * 1.08 + (n * (1 - f.left) - L * 2.18) * pose.x, y: y + sin(t * 0.8 + f.from) * 0.6)
                fish.draw(in: small, length: L, pose: pose)
                small.restoreGState()
            }
            _ = number(palette.water.rgb, edge: 4) // 물고기가 뒤로 지나가도 숫자가 읽히게 물색 테두리를 두른다
            _ = number(white)
            small.restoreGState()
        }
        guard goal != nil else { return nil }
        if let pour, pour.time < 1.7, step > 0 {
            for _ in 0..<Int((step * 300).rounded()) {
                rain.append(Drop(x: Double(Int.random(in: 0..<columns)), y: -Double.random(in: 0..<6), speed: Double.random(in: 26..<56)))
            }
        }
        small.setColor(palette.water.rgb)
        rain = rain.compactMap { drop in
            var drop = drop
            drop.y += drop.speed * step
            drop.speed += 60 * step
            small.fill(CGRect(x: drop.x, y: drop.y.rounded(), width: 1, height: 2))
            return drop.y < wave(drop.x) ? drop : nil
        }
        return (tank.goalRow, end)
    }

    /// 숫자를 그리고 오른쪽 끝을 돌려준다. was와 다른 자리만 위로 굴러 넘어간다.
    @discardableResult
    private func digits(_ text: String, was: String, u: Double, baseline: Double, size: Double, color: SIMD3<Double>, edge: Double = 0) -> Double {
        func split(_ s: String) -> (number: [Character], unit: String) {
            let unit = s.hasSuffix("ml") ? "ml" : "g"
            return (Array(s.dropLast(unit.count)), unit)
        }
        let (new, unit) = split(text), old = split(was).number
        small.setColor(color)
        small.setLineWidth(edge)
        small.setLineJoin(.round)
        small.setTextDrawingMode(edge > 0 ? .stroke : .fill)
        func draw(_ line: CTLine, _ x: Double, _ y: Double) {
            small.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, small)
        }
        var x = 5.0
        for (i, character) in new.enumerated() {
            let now = line(String(character), size), width = CTLineGetTypographicBounds(now, nil, nil, nil)
            let index = old.count - new.count + i, before = old.indices.contains(index) ? old[index] : nil
            let k = before == character ? 1 : ease(u * 1.6 - Double(new.count - i) * 0.1)
            small.saveGState()
            small.clip(to: CGRect(x: x - 1 - edge, y: baseline - size * 0.86, width: width + 2 + edge * 2, height: size * 1.02))
            if k < 1, let before { draw(line(String(before), size), x, baseline - k * size) }
            draw(now, x, baseline + (1 - k) * size)
            small.restoreGState()
            x += width
        }
        let last = line(unit, (size * 0.5).rounded())
        draw(last, x + 1.5, baseline)
        return x + 1.5 + CTLineGetTypographicBounds(last, nil, nil, nil)
    }

    private var lines: [String: CTLine] = [:]

    private func line(_ text: String, _ size: Double) -> CTLine {
        let key = "\(text)\(size)"
        if let line = lines[key] { return line }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .bold), .kern: -size * 0.033, // 초안의 글자 폭에 맞춘 자간
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ]))
        lines[key] = line
        return line
    }

    // MARK: 측정

    private func drawFinger(_ palette: Palette, _ still: Bool) {
        let x = Double(columns) / 2, m = Double(rows), y = m / 2
        func circle(_ r: Double) -> CGRect { CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2) }
        small.setColor(palette.fish.rgb)
        small.fillEllipse(in: circle(m * 0.11 * (still ? 1 : 1 + 0.08 * sin(clock * 3))))
        small.setLineWidth(1.8)
        for i in 0..<3 {
            let u = still ? Double(i + 1) / 4 : (clock * 0.42 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            small.setColor(palette.text.rgb, 1 - u)
            small.strokeEllipse(in: circle(m * (0.14 + u * 0.34)))
        }
    }

    private func drawCross(_ palette: Palette) {
        let x = Double(columns) / 2, y = Double(rows) / 2, r = Double(rows) * 0.2
        small.setColor(palette.fish.rgb)
        small.setLineWidth(3.4)
        small.setLineCap(.round)
        small.strokeLineSegments(between: [
            CGPoint(x: x - r, y: y - r), CGPoint(x: x + r, y: y + r), CGPoint(x: x + r, y: y - r), CGPoint(x: x - r, y: y + r),
        ])
    }

    private func drawMeter(_ text: String, _ added: Double, _ palette: Palette, _ step: Double, _ still: Bool) {
        let size = Tank(rows: rows).fontSize, m = Double(rows), middle = m / 2, r = m * 0.36
        // 메뉴 막대는 좁아서, 네 자리 숫자와 닿지 않게 컵을 오른쪽 끝에 붙인다.
        let x = rows > 30 ? Double(columns) * 0.8 : Double(columns) - r * 0.8 - 4
        digits(text, was: text, u: 1, baseline: (middle + size * 0.36).rounded(), size: size, color: palette.text.rgb)

        // 컵 크기를 모르므로 많아질수록 천천히 올라 넘치지 않게 한다.
        let goal = 1 - exp(-added / 350), before = glass ?? goal
        let level = still ? goal : before + (goal - before) * (1 - pow(0.88, step * 60))
        glass = level
        let sides = [
            CGPoint(x: x - r * 0.78, y: middle - r), CGPoint(x: x - r * 0.6, y: middle + r),
            CGPoint(x: x + r * 0.6, y: middle + r), CGPoint(x: x + r * 0.78, y: middle - r),
        ]
        small.saveGState()
        small.addLines(between: sides)
        small.closePath()
        small.clip()
        small.setColor(palette.water.rgb)
        small.move(to: CGPoint(x: x - r, y: m))
        for q in stride(from: x - r, through: x + r + 1, by: 1) {
            small.addLine(to: CGPoint(x: q, y: middle + r - level * r * 2 + sin(q * 0.3 + clock * 3) * 0.8 + (level > 0.001 ? 0 : 3)))
        }
        small.addLine(to: CGPoint(x: x + r + 1, y: m))
        small.fillPath()
        small.restoreGState()
        small.setColor(palette.text.rgb)
        small.setLineWidth(1.7)
        small.setLineJoin(.round)
        small.setLineCap(.butt)
        small.addLines(between: sides)
        small.strokePath()
    }

    // MARK: 점으로 옮기기

    /// 바뀐 점이 있으면 true를 돌려준다.
    private func compose(_ palette: Palette, _ goalLine: (row: Int, from: Double)?, follow: Double) -> Bool {
        let source = small.data!.assumingMemoryBound(to: UInt8.self), target = output.data!.assumingMemoryBound(to: UInt32.self)
        let width = columns * side, side = side
        func pack(_ rgb: SIMD3<Double>) -> UInt32 {
            let color = CGColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1).converted(to: space, intent: .defaultIntent, options: nil)!
            return color.components!.prefix(3).reduce(0) { $0 << 8 | UInt32((min(1, max(0, $1)) * 255).rounded()) }
        }
        let white = pack(SIMD3(repeating: 1)), ink = pack(palette.text.rgb + (palette.screen.rgb - palette.text.rgb) * 0.25), off = pack(palette.dotOff.rgb)
        // 점마다 도는 안쪽에서는 클로저를 쓰지 않는다. 부를 때마다 메인 스레드인지 검사해 두 배로 느려진다.
        let lineRow = goalLine?.row ?? -1, lineStart = goalLine?.from ?? 0
        var isChanged = false
        for row in 0..<rows {
            for column in 0..<columns {
                let index = row * columns + column, pixel = source + index * 4, opaque = UInt32(pixel[3])
                let onLine = row == lineRow && Double(column) > lineStart && column % 3 != 0 && (opaque < 128 || full > 0)
                sizes[index] += ((onLine ? 0.72 : Double(opaque) / 255) - sizes[index]) * follow
                let size = sizes[index], color: UInt32
                if size < 0.08 { color = off }
                else if onLine { color = opaque < 128 ? ink : white }
                else if opaque > 0 { // 투명도가 곱해진 값을 되돌린다
                    let red = UInt32(pixel[0]) * 255 / opaque, green = UInt32(pixel[1]) * 255 / opaque, blue = UInt32(pixel[2]) * 255 / opaque
                    color = min(255, red) << 16 | min(255, green) << 8 | min(255, blue)
                } else { color = off }

                let step = Int(min(1, size * 1.15) * 32), stamp = color << 6 | UInt32(step)
                guard stamped[index] != stamp else { continue }
                stamped[index] = stamp
                isChanged = true
                let mask = masks[step], red = color >> 16, green = color >> 8 & 255, blue = color & 255
                var out = target + row * side * width + column * side
                for y in 0..<side {
                    for x in 0..<side {
                        let cover = mask[y * side + x]
                        out[x] = cover << 24 | (red * cover / 255) << 16 | (green * cover / 255) << 8 | blue * cover / 255
                    }
                    out += width
                }
            }
        }
        return isChanged
    }
}
