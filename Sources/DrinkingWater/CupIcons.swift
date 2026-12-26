import AppKit
import SwiftUI

/// 임시 아이콘(24×24, 선). 오픈소스 아이콘을 고르면 `all`의 그림과 `svg`의 선 모양만 바꾸면 된다.
/// id는 저장된 컵이 가리키므로 바꾸지 않는다.
struct CupIcon: Identifiable {
    let id: String
    let name: LocalizedStringResource
    let path: String

    static let all = [
        CupIcon(id: "glass", name: "유리컵", path: "M6 3h12l-1.600 18H7.600zM6.800 11h10.400"),
        CupIcon(id: "tumbler", name: "텀블러", path: "M7 8h10l-1.200 13H8.200zM5.500 4h13v4h-13z"),
        CupIcon(id: "mug", name: "머그컵", path: "M4 5h12v12a3 3 0 0 1-3 3H7a3 3 0 0 1-3-3zM16 9h2a3 3 0 0 1 0 6h-2"),
        CupIcon(id: "bottle", name: "물병", path: "M9.500 2.500h5V6l2 3v11a1.500 1.500 0 0 1-1.500 1.500H9A1.500 1.500 0 0 1 7.500 20V9l2-3zM7.500 13h9"),
        CupIcon(id: "straw", name: "빨대 컵", path: "M6.500 9h11l-1.300 12H7.800zM4.500 9h15M12 9l1.500-6H17"),
        CupIcon(id: "teacup", name: "찻잔", path: "M3 7h14v4a6 6 0 0 1-6 6H9a6 6 0 0 1-6-6zM17 8.500h1.500a2.500 2.500 0 0 1 0 5h-2M4 20.500h12"),
        CupIcon(id: "wine", name: "와인잔", path: "M7 3h10l-.600 5.500a4.400 4.400 0 0 1-8.800 0zM12 13v7.500M8.500 20.500h7"),
        CupIcon(id: "kettle", name: "주전자", path: "M5 3h10l-1 5 1.500 4v7a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-7l1-4zM15.500 10.500h1a3 3 0 0 1 3 3v1a3 3 0 0 1-3 3h-1"),
        CupIcon(id: "drop", name: "물방울", path: "M12 3c3.500 4.500 6 7.500 6 11a6 6 0 0 1-12 0c0-3.500 2.500-6.500 6-11z"),
        CupIcon(id: "heart", name: "하트", path: "M12 20C5 15 3.500 11.500 3.500 8.700A4.200 4.200 0 0 1 12 7.500a4.200 4.200 0 0 1 8.500 1.200C20.500 11.500 19 15 12 20z"),
        CupIcon(id: "star", name: "별", path: "M12 3l2.700 5.700 6.300.800-4.600 4.300 1.200 6.200L12 17l-5.600 3 1.200-6.200L3 9.500l6.300-.800z"),
        CupIcon(id: "house", name: "집", path: "M4 11l8-7 8 7v9h-5.500v-5.500h-5V20H4z"),
    ]

    static func find(_ id: String) -> CupIcon { all.first { $0.id == id } ?? all[0] }

    /// margin은 24칸 바깥으로 더 보여 줄 칸 수
    private func svg(stroke: Double, fill: String, margin: Double) -> String {
        """
        <svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="\(-margin) \(-margin) \(24 + margin * 2) \(24 + margin * 2)" fill="\(fill)" stroke="#000" \
        stroke-width="\(stroke)" stroke-linecap="round" stroke-linejoin="round"><path d="\(path)"/></svg>
        """
    }

    @MainActor private static func images(stroke: Double, fill: String, margin: Double) -> [String: NSImage] {
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, NSImage(data: Data($0.svg(stroke: stroke, fill: fill, margin: margin).utf8)) ?? NSImage()) })
    }

    static let shapeMargin = 4.0
    @MainActor private static let lines = images(stroke: 2, fill: "none", margin: 0)
    @MainActor private static let shapes = images(stroke: 7, fill: "#000", margin: shapeMargin)
    @MainActor var nsImage: NSImage { Self.lines[id]! }
    /// 안까지 채우고 둘레를 넓힌 모양. 점 그림에서 아이콘 뒤를 비울 때 쓴다. 사방으로 `shapeMargin`칸씩 더 크다.
    @MainActor var shape: NSImage { Self.shapes[id]! }
    @MainActor var image: Image { Image(nsImage: nsImage).renderingMode(.template).resizable() }
}
