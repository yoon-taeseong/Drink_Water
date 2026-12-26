import SwiftUI

/// 창 위쪽의 점 화면. 초당 30번 그리고, paused면 멈춘다.
struct DotScreen: View {
    let renderer: DotRenderer
    let scene: DotRenderer.Scene
    /// 재는 동안의 무게. 터치마다 바뀌므로 그릴 때만 읽는다.
    let weight: () -> Double
    let isPaused: Bool
    let window: () -> NSWindow?

    @Environment(\.palette) private var palette
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size, isStill = reduceMotion || scene == .demo(still: true)
            // "동작 줄이기"에서는 한 장면만 그리되, 재는 동안의 무게는 천천히 바꿔 준다.
            TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : 1.0 / 30, paused: isPaused || isStill && !isWeighing)) { timeline in
                if let image = renderer.frame(
                    scene, weight: weight(), size: size, scale: scale, space: window()?.screen?.colorSpace?.cgColorSpace,
                    palette: palette, at: timeline.date, still: isPaused || isStill
                ) {
                    ZStack(alignment: .topLeading) {
                        Image(decorative: image, scale: scale)
                            .offset(x: inset(size.width).rounded(.down), y: inset(size.height).rounded(.down))
                        if case .demo = scene { example(renderer.demoLine) }
                    }
                }
            }
            if case .tank(_, _, let goal?) = scene {
                Text("목표 \(ml(goal))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 7)
                    .frame(height: 18)
                    .background(palette.screen)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 12)
                    .offset(y: inset(size.height) + (CGFloat(Tank(rows: count(size.height)).goalRow) + 0.5) * renderer.pitch - 9)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: 10)
                .fill(palette.screen.shadow(.inner(color: .black.opacity(0.2), radius: 1.5, y: 1)))
                .strokeBorder(.black.opacity(0.08))
                .shadow(color: .white, radius: 0, y: 1)
        }
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
    }

    /// 시연의 숫자를 실제 기록으로 읽지 않게 늘 "예시"를 붙인다.
    private func example(_ text: String) -> some View {
        HStack(spacing: 7) {
            Text("예시").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.screen)
                .padding(.horizontal, 6).frame(height: 18).background(palette.text, in: .rect(cornerRadius: 5))
            Text(text).font(.system(size: 12)).foregroundStyle(palette.text)
        }
        .offset(x: 14, y: 10)
    }

    private var isWeighing: Bool { if case .cup = scene { true } else { false } }
    private func count(_ length: CGFloat) -> Int { renderer.count(length) }
    private func inset(_ length: CGFloat) -> CGFloat { (length - CGFloat(count(length)) * renderer.pitch) / 2 }
}
