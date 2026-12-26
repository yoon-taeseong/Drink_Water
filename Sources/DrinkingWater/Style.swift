import SwiftUI

struct Tone: ShapeStyle, Equatable {
    let rgb: SIMD3<Double>

    init(_ hex: Int) {
        rgb = SIMD3(Double(hex >> 16 & 255), Double(hex >> 8 & 255), Double(hex & 255)) / 255
    }

    func resolve(in environment: EnvironmentValues) -> Color.Resolved {
        Color.Resolved(red: Float(rgb.x), green: Float(rgb.y), blue: Float(rgb.z))
    }
}

enum Style {
    static let windowSize = CGSize(width: 820, height: 560)
    static let windowMinSize = CGSize(width: 720, height: 500)
    static let calendarSize = CGSize(width: 700, height: 500)
    static let barHeight: CGFloat = 54
    static let bottomHeight: CGFloat = 268
    static let margin: CGFloat = 16
    static let dotPitch: CGFloat = 5
    static let popoverSize = CGSize(width: 300, height: 320)
    static let popoverDotPitch: CGFloat = 4
}

struct Palette: Equatable {
    var body = Tone(0xe2e4e7)
    var panel = Tone(0xf3f4f5)
    var screen = Tone(0xedeff0)
    var dotOff = Tone(0xdcdfe2)
    var text = Tone(0x1a1d20)
    var secondaryText = Tone(0x52585e)
    var water = Tone(0x2162bf)
    var fish = Tone(0xff5a1c)
    var fin = Tone(0xffb871)
    var lamp = Tone(0xff5a1c)
    var danger = Tone(0xcc5a54)
    var primary = Tone(0x0066d6)
    var isMono = false

    let button = Tone(0x1c1f22)
    let buttonText = Tone(0xffffff)
    let white = Tone(0xffffff)
    let gray = Tone(0xdfe2e5)
    let line = Tone(0xd5d8db)
    let hover = Tone(0xe9ebed)
    let dialog = Tone(0xf6f7f8)
    let dialogFill = Tone(0xe2e4e7)
    let edge = Tone(0x8e8e96)

    static let color = Palette()
    static let mono = Palette(
        body: Tone(0xe4e4e4), panel: Tone(0xf4f4f4), screen: Tone(0xeeeeee), dotOff: Tone(0xdedede),
        text: Tone(0x1c1c1c), secondaryText: Tone(0x555555), water: Tone(0x6a6a6a), fish: Tone(0x1c1c1c),
        fin: Tone(0xa2a2a2), lamp: Tone(0x1c1c1c), danger: Tone(0x767676), primary: Tone(0x1c1f22), isMono: true
    )
}

extension EnvironmentValues {
    @Entry var palette = Palette.color
}

struct CupColor: Identifiable {
    let id: String
    let name: LocalizedStringResource
    let tone: Tone

    static let all = [
        CupColor(id: "red", name: "빨강", tone: Tone(0xff3b30)), CupColor(id: "orange", name: "주황", tone: Tone(0xff9500)),
        CupColor(id: "yellow", name: "노랑", tone: Tone(0xffcc00)), CupColor(id: "green", name: "초록", tone: Tone(0x1fc45a)),
        CupColor(id: "sky", name: "하늘", tone: Tone(0x55a9f0)), CupColor(id: "blue", name: "파랑", tone: Tone(0x007aff)),
        CupColor(id: "indigo", name: "남색", tone: Tone(0x5856d6)), CupColor(id: "pink", name: "분홍", tone: Tone(0xe9406f)),
        CupColor(id: "purple", name: "보라", tone: Tone(0xc073e0)), CupColor(id: "brown", name: "갈색", tone: Tone(0xa2845e)),
        CupColor(id: "gray", name: "회색", tone: Tone(0x5b6770)), CupColor(id: "apricot", name: "살구", tone: Tone(0xd9a69f)),
    ]

    static func find(_ id: String) -> CupColor { all.first { $0.id == id } ?? all[4] }

    static func initial(_ index: Int) -> String { all[[4, 1, 3, 8, 7, 5, 2, 0, 6, 9, 10, 11][index % 12]].id }
}

func ml(_ value: Int) -> String { value.formatted(.number.locale(Days.locale)) + "ml" }
func grams(_ value: Double) -> String { Int(value.rounded()).formatted(.number.locale(Days.locale)) + "g" }
