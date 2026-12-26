import Foundation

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
    static let calibration: Float = 1.025

    private(set) var phase = Phase.finger
    private var deadline: TimeInterval
    private var firstSample: TimeInterval?
    private var samples: [(time: TimeInterval, pressure: Float)] = []

    init(at time: TimeInterval) {
        deadline = time + Self.timeout
    }

    mutating func checkTimeout(at time: TimeInterval) {
        switch phase {
        case .finger, .cup:
            if time >= deadline { phase = .failed(.timedOut) }
        case .done, .failed:
            break
        }
    }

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
