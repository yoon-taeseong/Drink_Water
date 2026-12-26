import SwiftUI

/// 누르면 살짝 들어가는 키
struct KeyButton: ButtonStyle {
    /// wide는 메뉴 막대에서 자리를 꽉 채우는 primary
    enum Kind { case primary, secondary, small, wide }
    var kind = Kind.primary

    func makeBody(configuration: Configuration) -> some View { Face(kind: kind, configuration: configuration) }

    private struct Face: View {
        let kind: Kind
        let configuration: Configuration
        @Environment(\.palette) private var palette
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let depth: CGFloat = kind == .small ? 1 : 2, pressed = configuration.isPressed, isPrimary = kind == .primary || kind == .wide
            let isOff = !isEnabled && kind != .wide // 팝오버는 끈 버튼을 스스로 흐리게 한다
            configuration.label
                .font(.system(size: 13, weight: kind == .small ? .regular : .semibold))
                .foregroundStyle(isOff ? palette.secondaryText : isPrimary ? palette.buttonText : palette.text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, kind == .small ? 10 : kind == .wide ? 6 : 15)
                .frame(maxWidth: kind == .wide ? .infinity : nil)
                .frame(height: kind == .small ? 26 : kind == .wide ? 36 : 32)
                .background {
                    RoundedRectangle(cornerRadius: kind == .small ? 7 : 8)
                        .fill((isOff ? palette.dialogFill : isPrimary ? palette.primary : hovering ? palette.white : palette.panel)
                            .shadow(.inner(color: .white.opacity(isOff ? 0 : isPrimary ? 0.2 : 1), radius: 0, y: 1)))
                        .brightness(isPrimary && hovering && !isOff ? 0.06 : 0)
                        .shadow(color: .black.opacity(pressed || isOff ? 0 : isPrimary ? 0.27 : 0.15), radius: 0, y: depth)
                }
                .offset(y: pressed ? depth : 0)
                .animation(.linear(duration: 0.08), value: pressed)
                .contentShape(.rect(cornerRadius: 8))
                .onHover { hovering = $0 }
        }
    }
}

/// 팝업의 둥근 버튼
struct PillButton: ButtonStyle {
    var isPrimary = false
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: isPrimary ? .semibold : .regular))
            .foregroundStyle(!isEnabled ? palette.secondaryText : isPrimary ? palette.buttonText : palette.text)
            .padding(.horizontal, 16)
            .frame(height: 30)
            .background(isPrimary && isEnabled ? palette.button : palette.dialogFill, in: .capsule)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .contentShape(.capsule)
    }
}

/// 모양은 그대로 두고 누를 때만 어두워진다. `.plain`과 달리 끈 버튼의 흐린 정도를 화면에서 정한다.
struct BareButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(configuration.isPressed ? -0.08 : 0)
    }
}

extension View {
    /// 맥은 처음 설정에서 Tab으로 글자 칸만 다닌다. 그 설정과 관계없이 버튼에도 Tab으로 가고 Space와 Enter로 누르게 한다.
    func tabStop(radius: CGFloat = 8, _ action: @escaping () -> Void) -> some View {
        focusable(false)
            .contentShape(.focusEffect, .rect(cornerRadius: radius))
            .focusable()
            .onKeyPress(keys: [.space, .return]) { _ in
                action()
                return .handled
            }
    }

    /// 여러 개 중 하나를 고르는 표. 표 전체가 Tab 한 자리이고 화살표로 고른다.
    func arrowPick(columns: Int, count: Int, index: Int, _ pick: @escaping (Int) -> Void) -> some View {
        focusable()
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { press in
                let step = [KeyEquivalent.leftArrow: -1, .rightArrow: 1, .upArrow: -columns, .downArrow: columns][press.key] ?? 0
                if (0..<count).contains(index + step) { pick(index + step) }
                return .handled
            }
    }
}

/// 처음 나타날 때 옆이나 위아래에서 들어온다. isOn이 거짓이거나 "동작 줄이기"에서는 바로 보인다.
struct Arrive: ViewModifier {
    let isOn: Bool
    var x: CGFloat = 0
    var y: CGFloat = 0
    let animation: Animation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    func body(content: Content) -> some View {
        let isWaiting = isOn && !arrived && !reduceMotion
        content
            .offset(x: isWaiting ? x : 0, y: isWaiting ? y : 0)
            .opacity(isWaiting ? 0 : 1)
            .onAppear { withAnimation(animation) { arrived = true } }
    }
}

/// 키보드로 고른 자리의 테두리
struct FocusRing: ViewModifier {
    let isOn: Bool
    var radius: CGFloat = 7
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.overlay {
            if isOn { RoundedRectangle(cornerRadius: radius + 2).inset(by: -2.5).stroke(palette.button.opacity(0.55), lineWidth: 3) }
        }
    }
}

struct Panel: ViewModifier {
    var isHovered = false
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: 10)
                .fill((isHovered ? palette.white : palette.panel).shadow(.inner(color: .white, radius: 0, y: 1)))
                .shadow(color: .black.opacity(0.13), radius: 1, y: 1)
        }
    }
}

struct Badge: View {
    let color: String
    let icon: String
    var size: CGFloat = 26
    var radius: CGFloat = 7
    @Environment(\.palette) private var palette

    var body: some View {
        CupIcon.find(icon).image
            .foregroundStyle(palette.white)
            .frame(width: size * 0.64, height: size * 0.64)
            .frame(width: size, height: size)
            .background(CupColor.find(color).tone, in: .rect(cornerRadius: radius))
            .grayscale(palette.isMono ? 1 : 0) // 흑백에서는 컵 색상의 밝기만 남긴다
            .accessibilityHidden(true)
    }
}

struct Lamp: View {
    let isOn: Bool
    var size: CGFloat = 7
    @Environment(\.palette) private var palette

    var body: some View {
        Circle()
            .fill((isOn ? palette.lamp : palette.gray).shadow(.inner(color: .black.opacity(isOn ? 0 : 0.2), radius: 0.5, y: 1)))
            .shadow(color: Color(palette.lamp.resolve(in: .init())).opacity(isOn ? 1 : 0), radius: 3)
            .frame(width: size, height: size)
    }
}
