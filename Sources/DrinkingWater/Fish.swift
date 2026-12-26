import CoreGraphics
import Foundation

private typealias V3 = SIMD3<Double>

private func mix(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }

/// 등뼈의 점마다 타원 단면을 세운 입체 물고기. 돌 때 납작해지지 않고 앞모습이 보인다.
/// 머리가 먼저 돌고 꼬리로 갈수록 늦게 따라가므로 몸이 C자로 휜다.
/// 좌표: x 오른쪽, y 위, z 보는 사람 쪽. 방향 0은 오른쪽, π/2는 정면, π는 왼쪽.
struct Fish {
    /// 정해진 길을 오가는 자세. 시각만으로 정해진다.
    struct Pose {
        /// 길의 왼쪽 끝 0에서 오른쪽 끝 1
        let x: Double
        /// nil이면 돌지 않고 계속 왼쪽을 본다.
        private let phase: Double?
        private let swim: Double
        fileprivate let beat: Double
        fileprivate let swing: Double

        private static let turn = 1.0

        /// swim은 한쪽으로 헤엄치는 초. 끝에 가까워지면 느려지고, 도는 동안에도 조금 더 나갔다 온다.
        init(time: Double, swim: Double, from: Double) {
            let turn = Self.turn, half = swim + turn
            let u = (time + from).truncatingRemainder(dividingBy: 2 * half)
            let v = u.truncatingRemainder(dividingBy: half)
            let over = 0.5 * turn / .pi / swim, p = min(1, v / swim)
            let out = v > swim ? over * sin(.pi * (v - swim) / turn) : 0
            let way = (over + 0.5 * p + 0.5 * ease(p) + out) / (1 + 2 * over)
            x = u >= half ? 1 - way : way
            phase = u
            self.swim = swim
            beat = time * 6.2
            swing = 0.34 + 0.26 * (1 - ease(min(v, abs(swim + turn / 2 - v)) / 1.3))
        }

        /// 계속 왼쪽을 보는 자세. 첫 실행의 시연에서 쓴다.
        init(leftAt time: Double) {
            (x, phase, swim, beat, swing) = (0, nil, 0, time * 6.2, 0.4)
        }

        /// lag초 전의 머리 방향
        fileprivate func yaw(_ lag: Double) -> Double {
            guard let phase else { return .pi }
            let half = swim + Self.turn
            var w = (phase - lag).truncatingRemainder(dividingBy: 2 * half)
            if w < 0 { w += 2 * half }
            let e = .pi * ease((w.truncatingRemainder(dividingBy: half) - swim) / Self.turn)
            return w < half ? e : .pi - e
        }
    }

    private enum Kind { case body(light: Double, up: Double, s: Double, k: Int), gill, tail, fin, eye(radius: Double, turn: Double) }
    private struct Part { let z: Double; let points: [CGPoint]; var rays: [[CGPoint]] = []; let kind: Kind }
    private struct Face { let d: V3, s: V3 }
    private struct Joint { var p: V3; let f: Face; let h: Double, w: Double }

    private static let lag = 0.36
    private static let cosTilt = cos(0.24), sinTilt = sin(0.24)
    /// 코에서 꼬리까지 [위치, 반높이, 반너비]
    private static let shape: [V3] = [
        V3(0, 0.03, 0.034), V3(0.04, 0.082, 0.076), V3(0.12, 0.138, 0.112), V3(0.25, 0.192, 0.138), V3(0.38, 0.21, 0.142),
        V3(0.52, 0.194, 0.124), V3(0.66, 0.148, 0.09), V3(0.8, 0.098, 0.055), V3(0.92, 0.07, 0.032), V3(1, 0.064, 0.022),
    ]

    let back: SIMD3<Double>, fin: SIMD3<Double>, eye: SIMD3<Double>
    private let belly: V3, dark: V3, shade: V3

    init(palette: Palette) {
        let white = V3(repeating: 1)
        back = palette.fish.rgb
        fin = palette.fin.rgb
        eye = palette.text.rgb
        belly = mix(back, white, 0.9)
        dark = mix(back, white, 0.25)
        shade = palette.isMono ? V3(repeating: 0.63) : V3(0.74, 0.6, 0.56)
    }

    private static func width(_ s: Double, _ k: Int) -> Double {
        let i = max(1, shape.firstIndex { $0[0] >= s } ?? 1), a = shape[i - 1], b = shape[i]
        return a[k] + (b[k] - a[k]) * ease((s - a[0]) / (b[0] - a[0]))
    }

    private static func screen(_ p: V3) -> CGPoint { CGPoint(x: p.x, y: p.z * sinTilt - p.y * cosTilt) }
    private static func depth(_ p: V3) -> Double { p.z * cosTilt + p.y * sinTilt }
    private static func at(_ o: V3, _ f: Face, _ a: Double, _ b: Double, _ c: Double) -> V3 {
        V3(o.x + f.d.x * a + f.s.x * c, o.y + b, o.z + f.d.z * a + f.s.z * c)
    }

    /// 길이 length인 물고기를 원점에 그린다.
    func draw(in g: CGContext, length L: Double, pose: Pose) {
        parts(L, pose).sorted { $0.z < $1.z }.forEach { paint($0, L, g) }
    }

    private func parts(_ L: Double, _ pose: Pose) -> [Part] {
        var parts: [Part] = []
        func face(_ s: Double) -> Face {
            let w = pose.yaw(s * Self.lag) + pose.swing * (s * s * 0.95 + 0.06) * sin(pose.beat - s * 2.7)
            return Face(d: V3(cos(w), 0, sin(w)), s: V3(-sin(w), 0, cos(w)))
        }
        let N = 20, M = 14 // 길이와 둘레의 조각 수. 더 늘려도 점 화면에서는 거의 같아 보이고 CPU만 더 쓴다.
        var spine: [Joint] = [], p = V3.zero
        for i in 0...N {
            let s = Double(i) / Double(N), f = face(s)
            if i > 0 { p -= f.d * L / Double(N) }
            spine.append(Joint(p: p, f: f, h: Self.width(s, 1) * L, w: Self.width(s, 2) * L))
        }
        let mid = spine[8].p
        for i in spine.indices { spine[i].p -= mid }
        func spot(_ s: Double) -> Joint {
            let x = min(s, 0.9999) * Double(N), i = Int(x), u = x - Double(i), a = spine[i], b = spine[i + 1]
            return Joint(p: mix(a.p, b.p, u), f: a.f, h: a.h + (b.h - a.h) * u, w: a.w + (b.w - a.w) * u)
        }
        func addFin(_ points: [V3], _ rays: [[V3]], _ kind: Kind) {
            parts.append(Part(
                z: points.reduce(0) { $0 + Self.depth($1) } / Double(points.count),
                points: points.map(Self.screen), rays: rays.map { $0.map(Self.screen) }, kind: kind
            ))
        }

        // 몸통: 이웃한 단면 사이를 조각으로 채운다
        struct Skin { let v: CGPoint, z: Double, n: V3, up: Double }
        let ring = spine.map { e in
            (0..<M).map { k -> Skin in
                let a = Double(k) / Double(M) * 2 * .pi, c = cos(a), n = sin(a)
                let q = Self.at(e.p, e.f, 0, c * e.h * (c < 0 ? 1.06 : 1), n * e.w)
                let m = V3(e.f.s.x * n / e.w, c / e.h, e.f.s.z * n / e.w)
                return Skin(v: Self.screen(q), z: Self.depth(q), n: m / (m * m).sum().squareRoot(), up: c)
            }
        }
        for i in 0..<N {
            for k in 0..<M {
                let a = ring[i][k], b = ring[i][(k + 1) % M], c = ring[i + 1][(k + 1) % M], d = ring[i + 1][k]
                let one = (b.v.x - a.v.x) * (d.v.y - a.v.y) - (b.v.y - a.v.y) * (d.v.x - a.v.x)
                let two = (d.v.x - c.v.x) * (b.v.y - c.v.y) - (d.v.y - c.v.y) * (b.v.x - c.v.x)
                if one + two > 0 { continue } // 뒤쪽 면
                let n = (a.n + b.n + c.n + d.n) / 4
                parts.append(Part(
                    z: (a.z + b.z + c.z + d.z) / 4, points: [a.v, b.v, c.v, d.v],
                    kind: .body(light: max(0, (n * V3(-0.28, 0.8, 0.53)).sum()), up: (a.up + b.up) / 2, s: (Double(i) + 0.5) / Double(N), k: k)
                ))
            }
        }

        // 아가미 덮개
        for k in 0..<M {
            let a = ring[5][k], b = ring[5][(k + 1) % M]
            guard max(abs(a.up), abs(b.up)) < 0.82, a.n.y * Self.sinTilt + a.n.z * Self.cosTilt > 0.1 else { continue }
            func arc(_ i: Int) -> CGPoint {
                let u = 1 - ring[5][i % M].up * ring[5][i % M].up, f = ring[4][i % M].v, t = ring[6][i % M].v
                return CGPoint(x: f.x + (t.x - f.x) * u, y: f.y + (t.y - f.y) * u)
            }
            parts.append(Part(z: a.z + 0.02 * L, points: [arc(k), arc(k + 1)], kind: .gill))
        }

        // 꼬리: 몸보다 더 늦게 따라오는 두 장의 막
        for side in [-1.0, 1.0] {
            let T = 6
            var q: [(p: V3, f: Face, u: Double)] = [], p = spine[N].p + spine[N].f.d * L * 0.03
            for i in 0...T {
                let u = Double(i) / Double(T), f = face(1 + u * 0.55)
                if i > 0 { p -= f.d * L * 0.5 / Double(T) }
                q.append((p, f, u))
            }
            func edge(_ i: Int, _ y: Double) -> V3 { Self.at(q[i].p, q[i].f, 0, y * L, side * q[i].u * (0.055 + abs(y) * 0.16) * L) }
            func line(_ y: Double, _ i: Int) -> V3 { edge(i, y * (0.045 + 0.25 * Double(i) / Double(T))) }
            let top = (0...T).map { edge($0, 0.045 + 0.27 * pow(q[$0].u, 1.1)) }
            let low = (0...T).map { edge($0, -0.045 - 0.23 * pow(q[$0].u, 1.1)) }
            let rays = [(0.82, 5.6), (0.55, 5.4), (0.28, 4.8), (0.02, 3.8), (-0.24, 4.8), (-0.5, 5.4), (-0.78, 5.6)].map { y, e in
                [line(y, 0), line(y, 3), mix(line(y, Int(e)), line(y, Int(e) + 1), e - Double(Int(e)))]
            }
            addFin(top + [edge(5, 0.13), edge(4, 0.02), edge(5, -0.1)] + low.reversed(), rays, .tail)
        }

        // 등지느러미
        let rise = [0.02, 0.13, 0.165, 0.14, 0.09, 0.02], sweep = [0.02, 0.05, 0.08, 0.1, 0.11, 0.08]
        let dorsal = [0.2, 0.3, 0.42, 0.54, 0.66, 0.76].enumerated().map { i, s -> [V3] in
            let e = spot(s), lean = sin(pose.beat * 0.5 - s * 3) * 0.035 * L
            return [Self.at(e.p, e.f, 0, e.h * 0.9, 0), Self.at(e.p, e.f, -sweep[i] * L, e.h * 0.9 + rise[i] * L, lean)]
        }
        addFin(dorsal.map { $0[0] } + dorsal.map { $0[1] }.reversed(), Array(dorsal[1..<5]), .fin)

        // 가슴, 배, 뒷지느러미
        func paddle(_ s: Double, _ side: Double, _ y: Double, _ len: Double, _ wide: Double, _ flap: Double) {
            let e = spot(s), o = Self.at(e.p, e.f, 0, y * e.h, side * e.w * 0.82)
            func tip(_ a: Double, _ k: Double) -> V3 {
                Self.at(o, e.f, -a * len * L * 0.82, -len * L * (0.62 + flap * 0.3) * k, side * len * L * (0.55 + flap * 0.5) * k)
            }
            addFin([o, tip(0.25 - wide, 0.9), tip(0.7, 1.12), tip(1.15, 0.82), tip(0.75, 0.22)],
                   [[o, tip(0.35, 0.95)], [o, tip(0.75, 0.98)], [o, tip(1, 0.7)]], .fin)
        }
        let flap = sin(pose.beat * 0.7)
        for side in [-1.0, 1.0] {
            paddle(0.31, side, -0.5, 0.2, 0.1, 0.5 + 0.5 * flap)
            paddle(0.56, side, -0.86, 0.15, 0.05, 0.25 - 0.2 * flap)
        }

        // 눈: 옆에서는 하나, 정면에서는 둘이 보인다
        for side in [-1.0, 1.0] {
            let e = spot(0.115), n = e.f.d * 0.55 + e.f.s * side * 0.83, see = 0.1 * Self.sinTilt + n.z * Self.cosTilt
            guard see >= 0.06 else { continue }
            let q = Self.at(e.p, e.f, 0, e.h * 0.2, side * e.w * 0.93)
            parts.append(Part(z: Self.depth(q) + L, points: [Self.screen(q)], kind: .eye(radius: 0.036 * L, turn: max(0.34, min(1, see * 1.15)))))
        }
        return parts
    }

    private func paint(_ part: Part, _ L: Double, _ g: CGContext) {
        let v = part.points
        switch part.kind {
        case .body(let light, let up, let s, let k):
            let base = mix(belly, back, ease((up + 0.95) / 1.15))
            let scaled = s > 0.28 && s < 0.9 && up > -0.45 && (Int((s * 20 + 0.5).rounded()) + k) % 2 != 0
            let l = 0.5 + light * 0.64 + (scaled ? 0.07 : 0) // 바닥에서 되비치는 빛 .5
            g.setColor(l > 0.94 ? mix(base, V3(repeating: 1), (l - 0.94) * 1.2) : mix(base * shade + dark * 0.12, base, l / 0.94))
            g.setLineWidth(0.7)
            g.setLineJoin(.round)
            g.addLines(between: v)
            g.closePath()
            g.drawPath(using: .fillStroke)
        case .gill:
            g.setColor(dark, 0.45)
            g.setLineWidth(L * 0.011)
            g.setLineCap(.round)
            g.strokeLineSegments(between: v)
        case .eye(let r, let turn):
            let w = r * turn
            func dot(_ rx: Double, _ ry: Double, _ color: V3, _ dx: Double = 0, _ dy: Double = 0) {
                g.setColor(color)
                g.fillEllipse(in: CGRect(x: v[0].x + dx - rx, y: v[0].y + dy - ry, width: rx * 2, height: ry * 2))
            }
            dot(w * 1.35, r * 1.35, belly)
            dot(w, r, eye)
            dot(r * 0.26, r * 0.3, V3(repeating: 1), w * 0.3, -r * 0.38)
        case .tail, .fin:
            // 막의 바깥 가장자리는 둥글게 잇는다
            func middle(_ i: Int) -> CGPoint {
                let a = v[i % v.count], b = v[(i + 1) % v.count]
                return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            }
            g.setColor(fin)
            g.move(to: middle(v.count - 1))
            for i in v.indices { g.addQuadCurve(to: middle(i), control: v[i]) }
            g.fillPath()
            g.setColor(mix(fin, dark, 0.55), 0.5)
            g.setLineWidth(max(0.5, L * 0.006))
            g.setLineCap(.round)
            for r in part.rays {
                g.move(to: r[0])
                if r.count > 2 { g.addQuadCurve(to: r[2], control: r[1]) } else { g.addLine(to: r[1]) }
                g.strokePath()
            }
        }
    }
}

extension CGContext {
    func setColor(_ rgb: SIMD3<Double>, _ alpha: Double = 1) {
        let color = CGColor(srgbRed: rgb.x, green: rgb.y, blue: rgb.z, alpha: alpha)
        setFillColor(color)
        setStrokeColor(color)
    }
}
