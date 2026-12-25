import Testing
@testable import DrinkingWater

/// 100Hz로 같은 압력을 넣고 끝난 시각을 돌려준다.
private func feed(_ weighing: inout Weighing, _ pressure: Float?, from start: Double, seconds: Double) -> Double {
    for i in 0..<Int(seconds * 100) {
        weighing.update(pressure: pressure, at: start + Double(i) / 100)
    }
    return start + seconds
}

@Test func subtractsFingerPressure() {
    var w = Weighing(at: 0)
    var t = feed(&w, 20, from: 0, seconds: 2.5)
    #expect(w.phase == .cup(tare: 20))
    t = feed(&w, 20, from: t, seconds: 2)
    #expect(w.phase == .cup(tare: 20))
    _ = feed(&w, 720, from: t, seconds: 4.5)
    #expect(w.phase == .done(weight: 700 * Weighing.calibration))
}

@Test func flickeringMetalCupFinishesAtMean() {
    var w = Weighing(at: 0)
    let t = feed(&w, 20, from: 0, seconds: 2.5)
    for i in 0..<300 {
        w.update(pressure: i.isMultiple(of: 2) ? 495 : 515, at: t + Double(i) / 100)
    }
    guard case .done(let weight) = w.phase else { Issue.record("확정되지 않음"); return }
    #expect(abs(weight - 485 * Weighing.calibration) < 1)
}

@Test func driftingPressureNeverFinishes() {
    var w = Weighing(at: 0)
    let t = feed(&w, 20, from: 0, seconds: 2.5)
    for i in 0..<500 {
        w.update(pressure: 300 + Float(i) / 10, at: t + Double(i) / 100)
    }
    #expect(w.phase == .cup(tare: 20))
}

@Test func liftingFinger() {
    var w = Weighing(at: 0)
    var t = feed(&w, 20, from: 0, seconds: 1.6)
    t = feed(&w, nil, from: t, seconds: 0.1)
    t = feed(&w, 20, from: t, seconds: 1.6)
    #expect(w.phase == .finger)
    t = feed(&w, 20, from: t, seconds: 0.6)
    w.update(pressure: nil, at: t)
    #expect(w.phase == .failed(.fingerLifted))
}

@Test func timesOutWithoutFrames() {
    var w = Weighing(at: 0)
    w.checkTimeout(at: 29.9)
    #expect(w.phase == .finger)
    w.checkTimeout(at: 30)
    #expect(w.phase == .failed(.timedOut))
}
