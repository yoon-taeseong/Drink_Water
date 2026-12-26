import Foundation

func ease(_ value: Double) -> Double {
    let u = min(1, max(0, value))
    return u * u * (3 - 2 * u)
}

/// 숫자와 물 높이의 자리. 단위는 점, 위가 0이다.
struct Tank {
    /// 목표 선의 높이(%)
    static let goal = 80.0

    let rows: Double
    let fontSize: Double
    /// 숫자의 밑줄 자리
    let baseline: Double
    /// 목표를 채우면 물이 숫자를 다 덮도록 더 올라가는 높이
    private let raise: Double

    init(rows: Int) {
        self.rows = Double(rows)
        fontSize = (self.rows * (rows > 38 ? 0.52 : 0.56)).rounded()
        raise = (self.rows * 0.07).rounded() + 1
        // 숫자 윗부분은 목표 선 위로 나온다.
        baseline = (fontSize * 0.74 + self.rows * (1 - Self.goal / 100)).rounded() + 2 - raise
    }

    var digitTop: Double { baseline - fontSize * 0.74 }
    var goalRow: Int { Int((rows * (1 - Self.goal / 100)).rounded()) - 1 }

    /// 물 높이(%). 더 마셔도 목표 선까지만 차고, 0이면 물결까지 바닥 아래로 숨긴다.
    static func level(_ share: Double) -> Double { share > 0 ? min(share, 1) * goal : -10 }

    /// 메뉴 막대의 가로 어항에서 물이 차는 칸. 오른쪽 끝이 목표이고, 목표를 채우기 전에는 끝 세 칸을 비워 1ml만 모자라도 덜 찬 것이 보인다.
    static func front(level: Double, columns: Double, isFull: Bool) -> Double {
        isFull ? columns : min(columns - 3, max(1, columns * level / goal))
    }

    func surface(level: Double, full: Double) -> Double {
        rows * (1 - level / 100) - raise * ease(full)
    }

    /// x 자리의 물 높이. 목표를 채우기 전에는 물결이 숫자 맨 위 세 점을 덮지 않는다.
    func wave(_ x: Double, time: Double, level: Double, full: Double, isFull: Bool) -> Double {
        let y = surface(level: level, full: full) + sin(x * 0.11 + time * 1.6) * 0.8 + sin(x * 0.05 - time) * 0.7
        return max(isFull ? 0 : digitTop + 3, y)
    }
}
