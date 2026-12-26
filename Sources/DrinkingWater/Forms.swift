import SwiftUI

private struct FormFrame<Content: View, Buttons: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 14, weight: .bold)).padding(.bottom, 16).accessibilityAddTraits(.isHeader)
            content
            Rectangle().fill(palette.line).frame(height: 1)
            HStack(spacing: 8) { buttons }.padding(.top, 14)
        }
        .font(.system(size: 13))
        .foregroundStyle(palette.text)
        .padding(EdgeInsets(top: 20, leading: 22, bottom: 18, trailing: 22))
        .frame(width: 400)
        .background(palette.dialog)
    }
}

private struct FieldBox: ViewModifier {
    let isFocused: Bool
    var isInvalid = false
    var height: CGFloat = 30
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 8)
            .frame(height: height)
            .background {
                RoundedRectangle(cornerRadius: 7).fill(palette.white)
                    .strokeBorder(isInvalid ? palette.text : palette.edge, lineWidth: isInvalid ? 2 : 1)
            }
            .modifier(FocusRing(isOn: isFocused))
    }
}

/// 컵 정보. 더할 때와 고칠 때 같은 창을 쓴다. 더할 때는 이 창을 닫은 뒤 무게를 잰다.
struct CupForm: View {
    static let maxName = 12
    /// "이름:"과 "색상:"의 자리. 영어는 더 길다.
    static let labelWidth: CGFloat = Days.isKorean ? 44 : 50

    let title: LocalizedStringKey
    let action: LocalizedStringKey
    let submit: (Cup) -> Void
    /// 새 컵이면 nil이다.
    let remove: (() -> Void)?
    @State private var cup: Cup
    @State private var showsIcons = false
    @FocusState private var isIconsFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    /// cup이 nil이면 새 컵이다.
    init(cup: Cup?, cups: [Cup], submit: @escaping (Cup) -> Void, remove: (() -> Void)? = nil) {
        title = cup.map { "‘\($0.name)’ 정보" } ?? "컵 추가"
        action = cup == nil ? "빈 컵 재기" : "확인"
        self.submit = submit
        self.remove = remove
        _cup = State(initialValue: cup ?? Self.newCup(cups))
    }

    static func newCup(_ cups: [Cup]) -> Cup {
        // 컵을 지운 뒤에도 이름이 겹치지 않게 아직 쓰지 않은 번호를 고른다.
        let numbered = ((cups.count + 1)...).lazy.map { String(localized: "컵 \($0)") }.first { name in !cups.contains { $0.name == name } }!
        return Cup(name: cups.isEmpty ? String(localized: "유리컵") : numbered, color: CupColor.initial(cups.count), icon: CupIcon.all[0].id, weight: 0)
    }

    /// 저장할 이름. 비었으면 저장할 수 없다.
    static func trimmed(_ name: String) -> String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxName)) }

    // body 안의 상수로 두면 안 된다. Enter 단축키는 처음 그릴 때의 값을 들고 있어서, 고친 이름이 버려진다.
    private var name: String { Self.trimmed(cup.name) }

    var body: some View {
        FormFrame(title: title) {
            CupNameField(name: $cup.name)
            HStack(alignment: .top, spacing: 0) {
                Text("색상:").frame(width: Self.labelWidth, height: 24, alignment: .leading).accessibilityHidden(true)
                CupColors(color: $cup.color).padding(.top, 2)
                Rectangle().fill(palette.line).frame(width: 1, height: 52).padding(.horizontal, 18)
                Text("아이콘:").frame(height: 24).accessibilityHidden(true)
                iconButton.padding(.leading, 10)
            }
            .padding(.top, 16)
            .padding(.bottom, 18)
        } buttons: {
            if let remove {
                let go = { remove(); dismiss() }
                Button(action: go) {
                    Text("삭제").foregroundStyle(palette.danger).padding(.horizontal, 16).frame(height: 30).contentShape(.capsule)
                }
                .buttonStyle(BareButton()).tabStop(radius: 15, go)
                .padding(.leading, -16) // 글자를 위의 "이름:"과 같은 줄에 맞춘다
            }
            Spacer()
            Button("취소") { dismiss() }.buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
            Button(action) {
                cup.name = name
                submit(cup)
                dismiss()
            }
            .buttonStyle(PillButton(isPrimary: true)).keyboardShortcut(.defaultAction).disabled(name.isEmpty)
        }
    }

    private var iconButton: some View {
        Button { showsIcons.toggle() } label: {
            Badge(color: cup.color, icon: cup.icon, size: 40, radius: 20)
                .frame(width: 48, height: 48)
                .overlay { Circle().strokeBorder(palette.button, lineWidth: 2) }
                .contentShape(.circle)
        }
        .buttonStyle(BareButton())
        .tabStop(radius: 24) { showsIcons.toggle() }
        .accessibilityLabel("아이콘 고르기, 지금 \(String(localized: CupIcon.find(cup.icon).name))")
        .popover(isPresented: $showsIcons, arrowEdge: .trailing) {
            CupIcons(icon: $cup.icon, columns: 4, gap: 5) { showsIcons = false }
                .foregroundStyle(palette.text)
                .focusEffectDisabled()
                .focused($isIconsFocused)
                .onKeyPress(keys: [.space, .return]) { _ in
                    showsIcons = false
                    return .handled
                }
                .onAppear { isIconsFocused = true }
                .padding(12)
                .preferredColorScheme(.light)
        }
    }
}

// 아래 세 칸은 컵 정보 창과 첫 실행의 판이 함께 쓴다.

struct CupNameField: View {
    @Binding var name: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 0) {
            Text("이름:").frame(width: CupForm.labelWidth, alignment: .leading).accessibilityHidden(true)
            TextField("이름", text: $name, prompt: Text(""))
                .accessibilityLabel("이름")
                .focused($isFocused)
                .modifier(FieldBox(isFocused: isFocused))
                .onChange(of: name) { if name.count > CupForm.maxName { name = String(name.prefix(CupForm.maxName)) } }
        }
        .task { isFocused = true } // 첫 실행의 판에서는 투명하게 나타나서, onAppear 때는 초점을 받지 못한다
    }
}

struct CupColors: View {
    @Binding var color: String
    var gap: CGFloat = 8
    var rowGap: CGFloat = 8
    @Environment(\.palette) private var palette

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: gap), count: 6), spacing: rowGap) {
            ForEach(CupColor.all) { item in
                let isSelected = item.id == color
                Button { color = item.id } label: {
                    Circle().fill(item.tone).strokeBorder(.black.opacity(0.2), lineWidth: 0.5)
                        .overlay { if isSelected { Circle().fill(palette.white).frame(width: 7.5, height: 7.5) } }
                        .frame(width: 20, height: 20)
                        .grayscale(palette.isMono ? 1 : 0)
                }
                .buttonStyle(BareButton())
                .focusable(false)
                .help(Text(item.name))
                .accessibilityLabel(Text(item.name))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(width: 120 + gap * 5)
        .arrowPick(columns: 6, count: CupColor.all.count, index: CupColor.all.firstIndex { $0.id == color } ?? 0) { color = CupColor.all[$0].id }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("색상")
    }
}

struct CupIcons: View {
    @Binding var icon: String
    let columns: Int
    let gap: CGFloat
    /// 마우스로 고른 뒤에 할 일
    var picked: () -> Void = {}
    @Environment(\.palette) private var palette

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: gap), count: columns), spacing: gap) {
            ForEach(CupIcon.all) { item in
                let isSelected = item.id == icon
                Button {
                    icon = item.id
                    picked()
                } label: {
                    item.image.frame(width: 22, height: 22).frame(width: 34, height: 34)
                        .background(palette.dialogFill, in: .circle)
                        .overlay { if isSelected { Circle().inset(by: -2).strokeBorder(palette.button, lineWidth: 2) } }
                        .contentShape(.circle)
                }
                .buttonStyle(BareButton())
                .focusable(false)
                .help(Text(item.name))
                .accessibilityLabel(Text(item.name))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .arrowPick(columns: columns, count: CupIcon.all.count, index: CupIcon.all.firstIndex { $0.id == icon } ?? 0) { icon = CupIcon.all[$0].id }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("아이콘")
    }
}

struct GoalForm: View {
    let submit: (Int) -> Void
    @State private var text: String
    @Environment(\.dismiss) private var dismiss

    init(goal: Int?, submit: @escaping (Int) -> Void) {
        self.submit = submit
        _text = State(initialValue: goal.map(String.init) ?? "")
    }

    private var goal: Int? { GoalFields.goal(text) } // `CupForm.name`처럼 누를 때 읽는다

    var body: some View {
        FormFrame(title: "하루 목표") {
            GoalFields(text: $text, detail: "오늘부터 적용합니다. 지난날의 어항은 그대로입니다.").padding(.bottom, 16)
        } buttons: {
            Spacer()
            Button("취소") { dismiss() }.buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
            Button("확인") {
                if let goal { submit(goal) }
                dismiss()
            }
            .buttonStyle(PillButton(isPrimary: true)).keyboardShortcut(.defaultAction).disabled(goal == nil)
        }
    }
}

/// 목표 칸과 그 아래의 설명. 목표 창과 첫 실행의 판이 함께 쓴다.
struct GoalFields: View {
    @Binding var text: String
    let detail: LocalizedStringKey
    /// 첫 실행의 판에서는 칸과 글자가 더 크다.
    var isLarge = false
    @FocusState private var isFocused: Bool
    @Environment(\.palette) private var palette

    /// 저장할 수 있는 목표. 비었거나 범위를 벗어났으면 nil이다.
    static func goal(_ text: String) -> Int? { Int(text).flatMap { Store.goalRange.contains($0) ? $0 : nil } }

    var body: some View {
        let isInvalid = Self.goal(text) == nil && !text.isEmpty
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("하루에").accessibilityHidden(true)
                TextField("하루 목표, ml", text: $text, prompt: Text(""))
                    .font(.system(size: isLarge ? 18 : 13, weight: isLarge ? .semibold : .regular))
                    .accessibilityLabel("하루 목표, ml")
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($isFocused)
                    .modifier(FieldBox(isFocused: isFocused, isInvalid: isInvalid, height: isLarge ? 36 : 30))
                    .frame(width: isLarge ? 112 : 96)
                    .onChange(of: text) { text = String(text.filter(\.isWholeNumber).prefix(5)) }
                    .onKeyPress(.upArrow) { step(100) }
                    .onKeyPress(.downArrow) { step(-100) }
                Stepper("100ml씩 바꾸기") { _ = step(100) } onDecrement: { _ = step(-100) }
                    .labelsHidden()
                    .accessibilityValue(text + "ml")
                Text("ml").accessibilityHidden(true)
            }
            .font(.system(size: isLarge ? 15 : 13))
            VStack(alignment: .leading, spacing: 2) {
                Text("100ml부터 9,900ml까지 정할 수 있습니다.")
                    .fontWeight(isInvalid ? .bold : .regular)
                    .foregroundStyle(isInvalid ? palette.text : palette.secondaryText)
                Text(detail).foregroundStyle(palette.secondaryText)
            }
        }
        .task { isFocused = true }
    }

    private func step(_ amount: Int) -> KeyPress.Result {
        let range = Store.goalRange
        text = String(min(range.upperBound, max(range.lowerBound, (Int(text) ?? 0) + amount)))
        return .handled
    }
}
