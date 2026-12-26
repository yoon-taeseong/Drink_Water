import SwiftUI

/// 재는 동안의 글. 화면과 VoiceOver가 함께 쓴다.
struct MeasureText {
    let title: String
    let detail: String

    @MainActor
    init(_ phase: Weighing.Phase, _ session: Session) {
        let isCup = session.target != .water
        switch phase {
        case .finger:
            title = String(localized: "손가락 하나를 가볍게 대세요")
            detail = String(localized: "트랙패드를 비우고, 소리가 날 때까지 그대로 두세요.")
        case .cup:
            title = isCup ? String(localized: "빈 컵을 올리세요") : String(localized: "물이 담긴 컵을 올리세요")
            detail = String(localized: "손가락은 그대로 두고, 컵에서 손을 떼세요.")
        case .done(let weight):
            if case .cup(let cup) = session.target {
                title = String(localized: "컵 무게 \(grams(Double(weight)))")
                detail = String(localized: "\(cup.name)의 무게로 등록할까요?")
            } else if let cup = session.store.cup, let water = session.store.water(fromTotal: Double(weight)) {
                title = String(localized: "\(ml(Int(water.rounded()))) 추가")
                detail = String(localized: "전체 \(grams(Double(weight)))에서 \(cup.name) \(grams(cup.weight))을 뺐습니다.") + Self.after(water, session)
            } else {
                title = String(localized: "물이 너무 적습니다")
                detail = String(localized: "다시 재거나, 취소하고 고른 컵이 맞는지 확인하세요.")
            }
        case .failed(.fingerLifted):
            title = String(localized: "손가락이 떨어졌습니다")
            detail = String(localized: "측정이 끝날 때까지 손가락을 대고 있어야 합니다.")
        case .failed(.timedOut):
            title = String(localized: "30초 안에 측정하지 못했습니다")
            detail = String(localized: "컵이 흔들리지 않게 놓고 다시 재 보세요.")
        }
    }

    func announce() {
        AccessibilityNotification.Announcement("\(title). \(detail)").post()
    }

    /// 저장하면 오늘 목표가 어떻게 되는지
    @MainActor
    private static func after(_ water: Double, _ session: Session) -> String {
        let store = session.store, today = session.today
        guard let goal = store.goal(on: today) else { return session.isToday ? "" : " " + String(localized: "오늘 기록에 저장합니다.") }
        let total = store.total(on: today), next = store.total(on: today, adding: water)
        if total >= goal { return "\n" + String(localized: "오늘 어항은 이미 가득 찼습니다.") }
        if next >= goal { return "\n" + String(localized: "저장하면 오늘 어항이 가득 찹니다.") }
        let left = ml(goal - next)
        return "\n" + (session.isToday ? String(localized: "저장하면 목표까지 \(left) 남습니다.") : String(localized: "오늘 기록에 저장하면 목표까지 \(left) 남습니다."))
    }
}

extension DotRenderer.Scene {
    /// 재는 동안의 점 그림
    @MainActor
    init(_ phase: Weighing.Phase, _ session: Session) {
        let cup = session.target == .water ? session.store.cup : nil
        switch phase {
        case .finger: self = .finger
        case .cup: self = .cup(empty: cup?.weight)
        case .done(let weight):
            guard let cup else { self = .result(grams(Double(weight)), water: 0); return }
            let water = max(0, Double(weight) - cup.weight)
            self = .result(ml(Int(water.rounded())), water: water)
        case .failed: self = .failed
        }
    }
}

struct MeasureBar: View {
    let session: Session
    @Environment(\.palette) private var palette

    var body: some View {
        let (cup, mode): (Cup?, String) = if case .cup(let draft) = session.target { (draft, String(localized: "컵 등록")) } else { (session.store.cup, String(localized: "물 측정")) }
        if let cup {
            HStack(spacing: 9) {
                Badge(color: cup.color, icon: cup.icon, size: 22)
                Text("\(mode) · \(cup.name)").font(.system(size: 13, weight: .bold)).foregroundStyle(palette.text)
                Spacer()
            }
        }
    }
}

/// 컵 무게로 클릭이 눌릴 수 있어 누를 것을 두지 않는다.
struct MeasurePanel: View {
    let phase: Weighing.Phase
    let session: Session
    let weight: () -> Double
    @Environment(\.palette) private var palette

    var body: some View {
        let text = MeasureText(phase, session)
        HStack(spacing: 28) {
            VStack(alignment: .leading, spacing: 8) {
                step("손가락 대기", isOn: phase == .finger)
                step("컵 올리기", isOn: isWeighing)
                step("결과 확인", isOn: isDone)
                Spacer()
            }
            .frame(width: 200, alignment: .leading)
            .accessibilityElement(children: .contain) // 단계와 안내를 섞지 않고 차례로 읽게 한다
            Rectangle().fill(palette.line).frame(width: 1)
            VStack(alignment: .leading, spacing: 6) {
                Text(text.title).font(.system(size: isDone ? 34 : 26, weight: .bold)).tracking(-0.5).foregroundStyle(palette.text)
                    .accessibilityAddTraits(.isHeader)
                Text(text.detail).font(.system(size: 14)).foregroundStyle(palette.secondaryText).lineSpacing(2)
                if isWeighing {
                    // VoiceOver로 무게를 읽는 자리. 화면에는 점으로 그린 숫자가 있다.
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityLabel("지금 무게 \(grams(weight()))").accessibilityAddTraits(.isStaticText)
                    }
                }
                Spacer()
                KeyHints(phase: phase, session: session)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 24)
        .modifier(Panel())
    }

    private var isWeighing: Bool { if case .cup = phase { true } else { false } }
    private var isDone: Bool { if case .done = phase { true } else { false } }

    private func step(_ name: LocalizedStringKey, isOn: Bool) -> some View {
        HStack(spacing: 10) {
            Lamp(isOn: isOn, size: 9)
            Text(name).font(.system(size: 13, weight: isOn ? .bold : .regular)).foregroundStyle(isOn ? palette.text : palette.secondaryText)
        }
        .frame(height: 30)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 지금 누를 수 있는 키. 메뉴 막대에서는 작게 그린다.
struct KeyHints: View {
    let phase: Weighing.Phase
    let session: Session
    var isSmall = false
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: isSmall ? 12 : 18) {
            ForEach(hints, id: \.1) { key, action in
                HStack(spacing: isSmall ? 5 : 8) {
                    if let key {
                        Text(key).font(.system(size: isSmall ? 11 : 12, weight: .semibold, design: .monospaced)).foregroundStyle(palette.text)
                            .padding(.horizontal, isSmall ? 7 : 8).padding(.vertical, isSmall ? 2 : 3)
                            .background {
                                RoundedRectangle(cornerRadius: 5).fill(palette.white).strokeBorder(.black.opacity(0.1))
                                    .shadow(color: .black.opacity(0.19), radius: 0, y: 1.5)
                            }
                    }
                    Text(action).foregroundStyle(palette.secondaryText)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.system(size: isSmall ? 12 : 13))
    }

    private var hints: [(String?, String)] {
        switch phase {
        case .finger, .cup: [("Esc", String(localized: "취소")), (nil, String(localized: "커서는 이 창 위에 두세요"))]
        case .done(let weight) where session.canSave(Double(weight)): [("Enter", String(localized: "저장")), ("Space", String(localized: "다시 재기")), ("Esc", String(localized: "취소"))]
        case .done, .failed: [("Space", String(localized: "다시 재기")), ("Esc", String(localized: "취소"))]
        }
    }
}
