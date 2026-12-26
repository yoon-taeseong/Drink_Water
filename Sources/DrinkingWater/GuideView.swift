import SwiftUI

/// 첫 실행의 1, 2단계에서 아래에 나오는 판. 지금 할 일 하나만 보여 준다. 자리와 크기는 `MeasurePanel`과 같다.
struct GuidePanel: View {
    let session: Session
    let trackpadMissing: Bool
    let focus: FocusState<Spot?>.Binding
    /// 컵을 막 저장해서 목표 칸이 옆에서 들어온다. 앱을 다시 열었을 때는 바로 보인다.
    let slides: Bool
    @Binding var cup: Cup
    @Binding var isNaming: Bool
    @Binding var goal: String
    let weigh: () -> Void
    let setGoal: () -> Void
    let skipGoal: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let store = session.store
        GeometryReader { geometry in
            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    mark(1, String(localized: "컵 등록"), isOn: session.step == .cup, isDone: !store.cups.isEmpty)
                    mark(2, String(localized: "하루 목표"), isOn: session.step == .goal, isDone: store.goal(on: session.today) != nil)
                    mark(3, String(localized: "첫 물 재기"), isOn: false, isDone: false)
                    Spacer(minLength: 0)
                }
                .frame(width: min(200, geometry.size.width - 548), alignment: .leading) // 창이 좁으면 오른쪽 칸을 먼저 남긴다
                .accessibilityElement(children: .contain)
                .accessibilityLabel("처음 할 일")
                Rectangle().fill(palette.line).frame(width: 1)
                VStack(alignment: .leading, spacing: 0) {
                    if session.step == .goal { goalPage } else if isNaming { cupPage } else { intro }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .contain)
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 24)
        }
        .font(.system(size: 13))
        .foregroundStyle(palette.text)
        .modifier(Panel())
    }

    private func mark(_ number: Int, _ name: String, isOn: Bool, isDone: Bool) -> some View {
        HStack(spacing: 10) {
            StepNumber(number: number, isOn: isOn, isDone: isDone)
            Text(name).fontWeight(isOn ? .bold : .regular).foregroundStyle(isOn || isDone ? palette.text : palette.secondaryText)
        }
        .frame(height: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isDone ? String(localized: "\(name) 끝남") : isOn ? name : String(localized: "\(name) 아직"))
        .accessibilityAddTraits(isOn ? [.isStaticText, .isSelected] : .isStaticText)
    }

    @ViewBuilder
    private var intro: some View {
        Text(trackpadMissing ? "내장 트랙패드를 찾지 못했습니다" : "트랙패드에 컵을 올리면\n마신 물을 재 줍니다")
            .font(.system(size: 26, weight: .bold)).tracking(-0.52).lineSpacing(2)
            .accessibilityAddTraits(.isHeader)
        Text(trackpadMissing
            ? "Force Touch 트랙패드가 있는 맥북에서만 잴 수 있습니다.\n맥북에서도 이 말이 나오면 앱을 종료했다가 다시 열어 보세요."
            : "빈 컵을 한 번만 재 두면, 다음부터는 물 무게만 셉니다.")
            .font(.system(size: 14)).lineSpacing(4).foregroundStyle(palette.secondaryText)
            .padding(.top, 13)
        Spacer(minLength: 0)
        if !trackpadMissing {
            let start = { isNaming = true }
            Button("컵 등록 (Space)", action: start)
                .buttonStyle(KeyButton())
                .tabStop(start)
                .focused(focus, equals: .register)
        }
    }

    @ViewBuilder
    private var cupPage: some View {
        title("어떤 컵을 쓰나요?", slides: true)
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 14) {
                CupNameField(name: $cup.name)
                CupColors(color: $cup.color, gap: 10.8, rowGap: 15)
            }
            .frame(width: 174)
            CupIcons(icon: $cup.icon, columns: 6, gap: 6).frame(width: 234)
        }
        .modifier(slide(1))
        Spacer(minLength: 0)
        Text("유리컵처럼 금속이 아니고 30g보다 무거운 컵을 비워서 준비하세요.")
            .font(.system(size: 12.5)).foregroundStyle(palette.secondaryText)
            .modifier(slide(2))
        buttons("이전", { isNaming = false }, "빈 컵 재기", weigh, isReady: !CupForm.trimmed(cup.name).isEmpty)
            .padding(.top, 10)
            .modifier(slide(3))
    }

    @ViewBuilder
    private var goalPage: some View {
        title("하루에 얼마나 마실까요?", slides: slides)
        GoalFields(text: $goal, detail: "마신 만큼 어항에 물이 차고, 물이 더 차면 금붕어가 나타납니다.", isLarge: true)
            .modifier(slide(1, isOn: slides))
        Spacer(minLength: 0)
        buttons("건너뛰기", skipGoal, "목표 정하기", setGoal, isReady: GoalFields.goal(goal) != nil)
            .modifier(slide(2, isOn: slides))
    }

    private func title(_ text: LocalizedStringKey, slides: Bool) -> some View {
        Text(text).font(.system(size: 20, weight: .bold)).tracking(-0.2)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 12)
            .modifier(slide(0, isOn: slides))
    }

    /// Enter는 오른쪽 버튼이다. 왼쪽 버튼에 Tab으로 가 있을 때만 그 버튼을 누른다.
    private func buttons(_ back: LocalizedStringKey, _ goBack: @escaping () -> Void, _ next: LocalizedStringKey, _ goNext: @escaping () -> Void, isReady: Bool) -> some View {
        HStack(spacing: 8) {
            Spacer()
            Button(back, action: goBack)
                .buttonStyle(KeyButton(kind: .secondary))
                .tabStop(goBack)
                .focused(focus, equals: .back)
            Button(next, action: goNext)
                .buttonStyle(KeyButton())
                .keyboardShortcut(focus.wrappedValue == .back ? nil : .defaultAction)
                .tabStop(goNext)
                .focused(focus, equals: .submit)
                .disabled(!isReady)
        }
    }

    private func slide(_ index: Int, isOn: Bool = true) -> Arrive {
        Arrive(isOn: isOn, x: 18, animation: .easeOut(duration: 0.32).delay(Double(index) * 0.04))
    }
}

/// 단계의 번호. 재는 동안의 둥근 불빛과 헷갈리지 않게 네모로 그린다.
struct StepNumber: View {
    let number: Int
    let isOn: Bool
    var isDone = false
    @Environment(\.palette) private var palette

    var body: some View {
        Text(isDone ? "✓" : "\(number)")
            .font(.system(size: 12, weight: .semibold, design: .monospaced))
            .foregroundStyle(isOn ? palette.panel : isDone ? palette.text : palette.secondaryText)
            .frame(width: 22, height: 22)
            .background(isOn ? AnyShapeStyle(palette.text) : isDone ? AnyShapeStyle(palette.gray) : AnyShapeStyle(.clear), in: .rect(cornerRadius: 6))
            .overlay { if !isOn { RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.17), lineWidth: 1.5) } }
            .accessibilityHidden(true)
    }
}
