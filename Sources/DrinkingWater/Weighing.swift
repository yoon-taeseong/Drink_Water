import Foundation

/// 한 번의 측정: 손가락 안정 → 영점 → 컵 안정 → 결과.
struct Weighing {
    enum Failure { case fingerLifted, timedOut }
    enum Phase: Equatable {
        case finger
        case cup(tare: Float)
        case done(weight: Float)
        case failed(Failure)
    }

    static let window: TimeInterval = 2
    static let maxNoise: Float = 25
    static let maxDrift: Float = 5
    static let minCup: Float = 30
    static let timeout: TimeInterval = 30
    /// 유리컵 524.7g을 9번 잰 평균이 511.8g이었다.
    /// shortcut: 한 기기에서 한 무게로만 맞춘 배율. 다른 맥을 지원할 때 기기별 보정으로 바꾼다.
    static let calibration: Float = 1.025

    private(set) var phase = Phase.finger
    private var deadline: TimeInterval
    private var firstSample: TimeInterval?
    private var samples: [(time: TimeInterval, pressure: Float)] = []

    init(at time: TimeInterval) {
        deadline = time + Self.timeout
    }

    /// 터치가 없으면 데이터가 오지 않을 수 있어 별도 타이머로 부른다.
    mutating func checkTimeout(at time: TimeInterval) {
        switch phase {
        case .finger, .cup:
            if time >= deadline { phase = .failed(.timedOut) }
        case .done, .failed:
            break
        }
    }

    /// `pressure`가 nil이면 손가락이 떨어진 것이다.
    mutating func update(pressure: Float?, at time: TimeInterval) {
        checkTimeout(at: time)
        switch phase {
        case .finger:
            guard let pressure else { return clearSamples() }
            if let tare = stableValue(adding: pressure, at: time) {
                phase = .cup(tare: tare)
                deadline = time + Self.timeout
                clearSamples()
            }
        case .cup(let tare):
            guard let pressure else { return phase = .failed(.fingerLifted) }
            if let value = stableValue(adding: pressure, at: time), value - tare >= Self.minCup {
                phase = .done(weight: (value - tare) * Self.calibration)
            }
        case .done, .failed:
            break
        }
    }

    private mutating func clearSamples() {
        samples.removeAll()
        firstSample = nil
    }

    /// 금속 컵은 터치가 계속 붙었다 떨어져 값이 흔들린다. 흔들려도 앞뒤 절반의 평균이 같으면 안정으로 본다.
    private mutating func stableValue(adding pressure: Float, at time: TimeInterval) -> Float? {
        samples.append((time, pressure))
        samples.removeAll { $0.time < time - Self.window }
        let start = firstSample ?? time
        firstSample = start
        guard time - start >= Self.window, samples.count >= 10 else { return nil }
        let values = samples.map(\.pressure)
        let sorted = values.sorted()
        let cut = sorted.count / 10
        guard sorted[sorted.count - 1 - cut] - sorted[cut] <= Self.maxNoise,
              abs(mean(values.prefix(values.count / 2)) - mean(values.suffix(values.count / 2))) <= Self.maxDrift
        else { return nil }
        return mean(sorted[cut..<(sorted.count - cut)])
    }

    private func mean(_ values: ArraySlice<Float>) -> Float {
        values.reduce(0, +) / Float(values.count)
    }
}
