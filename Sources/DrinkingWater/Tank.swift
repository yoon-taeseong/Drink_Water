import Foundation

func ease(_ value: Double) -> Double {
    let u = min(1, max(0, value))
    return u * u * (3 - 2 * u)
}

struct Tank {
    static let goal = 80.0

    let rows: Double
    let fontSize: Double
    let baseline: Double
    private let raise: Double

    init(rows: Int) {
        self.rows = Double(rows)
        fontSize = (self.rows * (rows > 38 ? 0.52 : 0.56)).rounded()
        raise = (self.rows * 0.07).rounded() + 1
        baseline = (fontSize * 0.74 + self.rows * (1 - Self.goal / 100)).rounded() + 2 - raise
    }

    var digitTop: Double { baseline - fontSize * 0.74 }
    var goalRow: Int { Int((rows * (1 - Self.goal / 100)).rounded()) - 1 }

    static func level(_ share: Double) -> Double { share > 0 ? min(share, 1) * goal : -10 }

    static func front(level: Double, columns: Double, isFull: Bool) -> Double {
        isFull ? columns : min(columns - 3, max(1, columns * level / goal))
    }

    func surface(level: Double, full: Double) -> Double {
        rows * (1 - level / 100) - raise * ease(full)
    }

    func wave(_ x: Double, time: Double, level: Double, full: Double, isFull: Bool) -> Double {
        let y = surface(level: level, full: full) + sin(x * 0.11 + time * 1.6) * 0.8 + sin(x * 0.05 - time) * 0.7
        return max(isFull ? 0 : digitTop + 3, y)
    }
}
