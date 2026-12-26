import SwiftUI

private struct FormFrame<Content: View, Buttons: View>: View {
    let title: String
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
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .padding(.horizontal, 8)
            .frame(height: 30)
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

    let title: String
    let action: String
    let submit: (Cup) -> Void
    /// 새 컵이면 nil이다.
    let remove: (() -> Void)?
    @State private var cup: Cup
    @State private var showsIcons = false
    @FocusState private var isNameFocused: Bool
    @FocusState private var isIconsFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    /// cup이 nil이면 새 컵이다.
    init(cup: Cup?, cups: [Cup], submit: @escaping (Cup) -> Void, remove: (() -> Void)? = nil) {
        title = cup.map { "‘\($0.name)’ 정보" } ?? "컵 추가"
        action = cup == nil ? "빈 컵 재기" : "확인"
        self.submit = submit
        self.remove = remove
        // 컵을 지운 뒤에도 이름이 겹치지 않게 아직 쓰지 않은 번호를 고른다.
        let number = ((cups.count + 1)...).first { n in !cups.contains { $0.name == "컵 \(n)" } }!
        _cup = State(initialValue: cup ?? Cup(
            name: cups.isEmpty ? "유리컵" : "컵 \(number)", color: CupColor.initial(cups.count), icon: CupIcon.all[0].id, weight: 0
        ))
    }

    private var name: String { String(cup.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxName)) }

    var body: some View {
        FormFrame(title: title) {
            HStack(spacing: 0) {
                Text("이름:").frame(width: 44, alignment: .leading).accessibilityHidden(true)
                TextField("이름", text: $cup.name, prompt: Text(""))
                    .accessibilityLabel("이름")
                    .focused($isNameFocused)
                    .modifier(FieldBox(isFocused: isNameFocused))
                    .onChange(of: cup.name) { if cup.name.count > Self.maxName { cup.name = String(cup.name.prefix(Self.maxName)) } }
            }
            HStack(alignment: .top, spacing: 0) {
                Text("색상:").frame(width: 44, height: 24, alignment: .leading).accessibilityHidden(true)
                colors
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
        .onAppear { isNameFocused = true }
    }

    private var colors: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 8), count: 6), spacing: 8) {
            ForEach(CupColor.all) { color in
                let isSelected = color.id == cup.color
                Button { cup.color = color.id } label: {
                    Circle().fill(color.tone).strokeBorder(.black.opacity(0.2), lineWidth: 0.5)
                        .overlay { if isSelected { Circle().fill(palette.white).frame(width: 7.5, height: 7.5) } }
                        .frame(width: 20, height: 20)
                        .grayscale(palette.isMono ? 1 : 0)
                }
                .buttonStyle(BareButton())
                .focusable(false)
                .help(color.name)
                .accessibilityLabel(color.name)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(width: 160)
        .arrowPick(columns: 6, count: CupColor.all.count, index: CupColor.all.firstIndex { $0.id == cup.color } ?? 0) { cup.color = CupColor.all[$0].id }
        .padding(.top, 2)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("색상")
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
        .accessibilityLabel("아이콘 고르기, 지금 \(CupIcon.find(cup.icon).name)")
        .popover(isPresented: $showsIcons, arrowEdge: .trailing) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(34), spacing: 5), count: 4), spacing: 5) {
                ForEach(CupIcon.all) { icon in
                    let isSelected = icon.id == cup.icon
                    Button {
                        cup.icon = icon.id
                        showsIcons = false
                    } label: {
                        icon.image.frame(width: 22, height: 22).frame(width: 34, height: 34)
                            .background(palette.dialogFill, in: .circle)
                            .overlay { if isSelected { Circle().inset(by: -2).strokeBorder(palette.button, lineWidth: 2) } }
                            .contentShape(.circle)
                    }
                    .buttonStyle(BareButton())
                    .focusable(false)
                    .help(icon.name)
                    .accessibilityLabel(icon.name)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .foregroundStyle(palette.text)
            .arrowPick(columns: 4, count: CupIcon.all.count, index: CupIcon.all.firstIndex { $0.id == cup.icon } ?? 0) { cup.icon = CupIcon.all[$0].id }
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

struct GoalForm: View {
    let submit: (Int) -> Void
    @State private var text: String
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    init(goal: Int?, submit: @escaping (Int) -> Void) {
        self.submit = submit
        _text = State(initialValue: goal.map(String.init) ?? "")
    }

    private var goal: Int? { Int(text).flatMap { Store.goalRange.contains($0) ? $0 : nil } }

    var body: some View {
        let isInvalid = goal == nil && !text.isEmpty
        FormFrame(title: "하루 목표") {
            HStack(spacing: 8) {
                Text("하루에").accessibilityHidden(true)
                TextField("하루 목표, ml", text: $text, prompt: Text(""))
                    .accessibilityLabel("하루 목표, ml")
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($isFocused)
                    .modifier(FieldBox(isFocused: isFocused, isInvalid: isInvalid))
                    .frame(width: 96)
                    .onChange(of: text) { text = String(text.filter(\.isWholeNumber).prefix(5)) }
                    .onKeyPress(.upArrow) { step(100) }
                    .onKeyPress(.downArrow) { step(-100) }
                Stepper("100ml씩 바꾸기") { _ = step(100) } onDecrement: { _ = step(-100) }
                    .labelsHidden()
                    .accessibilityValue(text + "ml")
                Text("ml").accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("100ml부터 9,900ml까지 정할 수 있습니다.")
                    .fontWeight(isInvalid ? .bold : .regular)
                    .foregroundStyle(isInvalid ? palette.text : palette.secondaryText)
                Text("오늘부터 적용합니다. 지난날의 어항은 그대로입니다.").foregroundStyle(palette.secondaryText)
            }
            .padding(.top, 12)
            .padding(.bottom, 16)
        } buttons: {
            Spacer()
            Button("취소") { dismiss() }.buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
            Button("확인") {
                if let goal { submit(goal) }
                dismiss()
            }
            .buttonStyle(PillButton(isPrimary: true)).keyboardShortcut(.defaultAction).disabled(goal == nil)
        }
        .onAppear { isFocused = true }
    }

    private func step(_ amount: Int) -> KeyPress.Result {
        let range = Store.goalRange
        text = String(min(range.upperBound, max(range.lowerBound, (Int(text) ?? 0) + amount)))
        return .handled
    }
}
