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
        /// 첫 실행의 재는 방법 시연. still이면 한 장면만 보여 준다.
        case demo(still: Bool)
        /// 첫 실행에서 고르고 있는 컵
        case mine(Cup)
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
    /// 시연을 시작한 뒤의 초. `clock`과 달리 시연을 열 때마다 처음부터 센다.
    private var demoTime = 0.0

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
        case .demo(let isStill):
            demoTime = isStill ? Demo.still : demoTime + step
            drawDemo(demoTime.truncatingRemainder(dividingBy: Demo.loop), palette)
        case .mine(let cup): drawMine(cup, palette)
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
        demoTime = 0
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

    /// 기본 자간은 초안의 숫자 폭에 맞춘 것이다.
    private func line(_ text: String, _ size: Double, kern: Double = -0.033) -> CTLine {
        let key = "\(text)\(size) \(kern)"
        if let line = lines[key] { return line }
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: .bold), .kern: size * kern,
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

    // MARK: 첫 실행

    /// 좌표와 시각은 design/firstrun/1-guide.html의 `demo`, `macbook`, `glass`, `mine`, `LINES`의 값이다.
    private enum Demo {
        /// 되풀이하는 초
        static let loop = 13.0
        /// 멈춘 한 장면의 시각
        static let still = 5.6
        static let lines = [
            (0, String(localized: "손가락 하나를 대고")), (2.3, String(localized: "그대로 둔 채 컵을 올리면")), (4.9, String(localized: "컵 무게를 빼고 물만 셉니다")),
            (7.4, String(localized: "목표를 정하면 마신 만큼 어항에 물이 찹니다")),
        ]
    }

    /// 마지막으로 그린 시연 장면의 설명. 그림과 어긋나지 않게 `frame`을 부른 뒤에 읽는다.
    var demoLine: String {
        Demo.lines.last { $0.0 <= demoTime.truncatingRemainder(dividingBy: Demo.loop) }!.1
    }

    /// 맥북을 위에서 보고, 손가락을 댄 채 컵을 올리면 물의 양이 나오고 어항이 차는 것까지 보여 준다. k는 한 바퀴 안의 초다.
    private func drawDemo(_ k: Double, _ palette: Palette) {
        func span(_ a: Double, _ b: Double) -> Double { ease((k - a) / (b - a)) }
        let n = Double(columns), m = Double(rows), t = clock, size = Tank(rows: rows).fontSize, baseline = (m / 2 + size * 0.36).rounded()
        let shown = 1 - span(7, 7.7), out = span(Demo.loop - 0.7, Demo.loop)

        if shown > 0 {
            let pad = drawMacBook(palette, shown), r = max(2, m * 0.068), x = pad.minX + 4 + r * 1.2, y = pad.maxY - 4 - r * 1.2, land = span(0.7, 1.2)
            func circle(_ y: Double, _ r: Double) -> CGRect { CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2) }
            // 손가락이 먼저 닿고, 컵이 내려온 뒤에도 그대로 있다.
            if k > 1.2 {
                small.setLineWidth(1.2)
                for i in 0..<2 {
                    let wave = ((k - 1.2) * 0.7 + Double(i) / 2).truncatingRemainder(dividingBy: 1)
                    small.setColor(palette.fish.rgb, (1 - wave) * shown)
                    small.strokeEllipse(in: circle(y, r + 1 + wave * m * 0.09))
                }
            }
            small.setColor(palette.fish.rgb, land * shown)
            small.fillEllipse(in: circle(y + (1 - land) * 4, r))
            let down = span(2.3, 3.1)
            if down > 0 {
                drawGlass(
                    x: pad.minX + pad.width * 0.66, y: pad.maxY - m * 0.11 - (1 - down) * m * 0.7, height: m * 0.56, palette, min(1, down * 2) * shown
                )
            }
        }

        // 숫자: 0g → 컵과 물 → 물만 → 하루 동안 쌓인 양
        let all = grams(554 * span(3.1, 4))
        let (now, was, u): (String, String, Double) = k < 4.9 ? (all, all, 1)
            : k < 8.2 ? (k < 5.3 ? "216g" : "216ml", "554g", (k - 4.9) / 0.7)
            : k < 9.7 ? ("648ml", "216ml", (k - 8.2) / 0.7) : ("1,296ml", "648ml", (k - 9.7) / 0.7)
        func number(_ color: SIMD3<Double>, edge: Double = 0) -> Double {
            digits(now, was: was, u: u, baseline: baseline, size: size, color: color, edge: edge)
        }
        var end = 0.0
        if k > 1.7 {
            small.saveGState()
            small.setAlpha(1 - out)
            end = number(palette.text.rgb)
            small.restoreGState()
        }

        let level = (0.3 * span(7.4, 8.6) + 0.34 * span(9.4, 10.6)) * (1 - out), top = m * (1 - level)
        guard level > 0.02 else { return }
        small.saveGState()
        small.move(to: CGPoint(x: 0, y: m))
        for x in stride(from: 0, through: n + 1, by: 2) { small.addLine(to: CGPoint(x: x, y: top + sin(x * 0.11 + t * 1.6) * 0.8 + sin(x * 0.05 - t) * 0.7)) }
        small.addLine(to: CGPoint(x: n + 1, y: m))
        small.closePath()
        small.clip()
        small.clear(CGRect(x: 0, y: 0, width: n, height: m))
        small.setColor(palette.water.rgb)
        small.fill(CGRect(x: 0, y: 0, width: n, height: m))
        let L = min(m * 0.5, (m - top) * 1.2)
        if L > 9 {
            let left = 1 - min(1, max(0, (k - 8.4) / 3.8)), start = n + L, stop = max(n * 0.62, end + 4 + L * 0.6)
            small.saveGState()
            small.translateBy(x: start + (stop - start) * (1 - left * left), y: max(top + L * 0.4, m - L * 0.5))
            Fish(palette: palette).draw(in: small, length: L, pose: Fish.Pose(leftAt: t))
            small.restoreGState()
        }
        _ = number(palette.water.rgb, edge: 4)
        _ = number(SIMD3(repeating: 1))
        small.restoreGState()
    }

    /// 위에서 본 맥북: 바깥 윤곽, 키보드, 트랙패드. 트랙패드의 자리를 돌려준다.
    private func drawMacBook(_ palette: Palette, _ alpha: Double) -> CGRect {
        let h = Double(rows) - 3, isBig = rows > 38, key = isBig ? 4.0 : 3, keys = isBig ? 12.0 : 9, w = key * 14 + 7, x = Double(columns) - 6 - w
        let width = (w * 0.62).rounded(), top = 1 + 3 + keys + 2
        let pad = CGRect(x: x + ((w - width) / 2).rounded(), y: top, width: width, height: h - 1 - top)
        func box(_ rect: CGRect, _ radius: Double) {
            small.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerWidth: radius, cornerHeight: radius, transform: nil))
            small.strokePath()
        }
        small.setLineWidth(1)
        small.setColor(palette.text.rgb, 0.6 * alpha)
        box(CGRect(x: x, y: 1, width: w, height: h), 4)
        small.setColor(palette.text.rgb, 0.34 * alpha)
        for row in 0..<3 {
            for column in 0..<14 { small.fill(CGRect(x: x + 4 + Double(column) * key, y: 4 + Double(row) * key, width: key - 1, height: key - 1)) }
        }
        small.setColor(palette.text.rgb, 0.95 * alpha)
        box(pad, 2)
        return pad
    }

    /// 살짝 위에서 본 유리컵. (x, y)는 바닥 가운데다.
    private func drawGlass(x: Double, y: Double, height h: Double, _ palette: Palette, _ alpha: Double) {
        let fill = 0.62
        func radius(_ u: Double) -> Double { h * (0.3 + 0.1 * u) }
        func oval(_ u: Double, _ shrink: Double = 0) -> CGRect {
            let a = radius(u) - shrink, b = h * 0.1 * (shrink > 0 ? 0.8 : 1)
            return CGRect(x: x - a, y: y - h * u - b, width: a * 2, height: b * 2)
        }
        /// 높이 from에서 to까지의 옆면과 앞쪽 바닥. closed면 뒤쪽 가장자리로 닫는다.
        func side(_ from: Double, _ to: Double, closed: Bool) -> CGPath {
            func ring(_ u: Double) -> CGAffineTransform { CGAffineTransform(translationX: x, y: y - h * u).scaledBy(x: radius(u), y: h * 0.1) }
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x - radius(to), y: y - h * to))
            path.addArc(center: .zero, radius: 1, startAngle: .pi, endAngle: 0, clockwise: true, transform: ring(from))
            path.addLine(to: CGPoint(x: x + radius(to), y: y - h * to))
            if closed {
                path.addArc(center: .zero, radius: 1, startAngle: 0, endAngle: .pi, clockwise: true, transform: ring(to))
                path.closeSubpath()
            }
            return path
        }
        let water = palette.water.rgb
        small.saveGState()
        small.setAlpha(alpha)
        for (color, path) in [
            (palette.screen.rgb, side(0, 1, closed: true)), (water, side(0.04, fill, closed: true)),
            (water + (SIMD3(repeating: 1) - water) * 0.45, CGPath(ellipseIn: oval(fill, 0.6), transform: nil)),
        ] {
            small.setColor(color)
            small.addPath(path)
            small.fillPath()
        }
        small.setColor(palette.text.rgb)
        small.setLineWidth(1.5)
        small.setLineJoin(.round)
        small.addPath(side(0, 1, closed: false))
        small.strokePath()
        small.strokeEllipse(in: oval(1))
        small.restoreGState()
    }

    /// 고르고 있는 컵. 이름은 왼쪽에, 아이콘은 트랙패드 위에 그린다.
    private func drawMine(_ cup: Cup, _ palette: Palette) {
        let m = Double(rows), pad = drawMacBook(palette, 0.55), k = m * 0.62 / 24, icon = CupIcon.find(cup.icon)
        let rect = CGRect(x: pad.midX - 12 * k, y: pad.maxY - m * 0.08 - 21.5 * k, width: 24 * k, height: 24 * k)
        func put(_ image: NSImage, _ rect: CGRect, _ color: SIMD3<Double>) {
            small.beginTransparencyLayer(auxiliaryInfo: nil)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: small, flipped: true)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSGraphicsContext.restoreGraphicsState()
            small.setBlendMode(.sourceIn)
            small.setColor(color)
            small.fill(CGRect(x: 0, y: 0, width: columns, height: rows))
            small.endTransparencyLayer()
        }
        put(icon.shape, rect.insetBy(dx: -CupIcon.shapeMargin * k, dy: -CupIcon.shapeMargin * k), palette.screen.rgb)
        put(icon.nsImage, rect, (palette.isMono ? palette.text : CupColor.find(cup.color).tone).rgb) // 흑백에서 밝기만 남기면 노란 컵이 바탕에 묻힌다

        let room = pad.minX - (pad.width * 0.31).rounded(.down) - 14, big = (m * 0.46).rounded()
        func width(_ line: CTLine) -> Double { CTLineGetTypographicBounds(line, nil, nil, nil) }
        let size = max(rows > 38 ? 15 : 13, min(big, (big * room / max(1, width(line(cup.name, big, kern: 0)))).rounded(.down)))
        let name = line(cup.name, size, kern: 0)
        small.setColor(palette.text.rgb)
        small.setTextDrawingMode(.fill)
        small.textPosition = CGPoint(x: 6, y: (m / 2 + size * 0.32).rounded())
        CTLineDraw(CTLineCreateTruncatedLine(name, room, .end, line("…", size, kern: 0)) ?? name, small)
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
