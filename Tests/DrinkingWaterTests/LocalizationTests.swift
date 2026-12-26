import Foundation
import Testing

/// 코드에 쓴 한국어가 영어 표의 왼쪽이다. 빠뜨리면 영어 화면에 한국어가 나온다.
@Test func everyKoreanTextHasEnglish() throws {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let table = try #require(NSDictionary(contentsOf: root.appending(path: "Resources/en.lproj/Localizable.strings")) as? [String: String])
    let keys = table.keys.map { $0.replacing("\n", with: "\\n").replacing("%%", with: "%") }

    let sources = root.appending(path: "Sources/DrinkingWater")
    for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) {
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
            // 주석을 빼고, 끼워 넣은 값과 따옴표에서 끊은 조각이 표에 있는지 본다.
            for text in line.replacing(/(^|\s)\/\/.*/, with: "").matches(of: /[가-힣][^"\\]*(\\n[^"\\]*)*/) {
                #expect(keys.contains { $0.contains(text.output.0) }, "\(file.lastPathComponent): \(text.output.0)")
            }
        }
    }

    // 끼워 넣는 값의 종류가 다르면 앱이 꺼지거나 엉뚱한 글자가 나온다.
    func values(_ text: String) -> [(place: Int?, kind: Substring)] {
        text.matches(of: /%(?:(\d)\$)?(@|lld)/).map { ($0.output.1.flatMap { Int($0) }, $0.output.2) }
    }
    for (korean, english) in table {
        #expect(english.firstMatch(of: /[가-힣]/) == nil, "\(korean)")
        let kinds = values(korean).map(\.kind)
        for (index, value) in values(english).enumerated() {
            let place = (value.place ?? index + 1) - 1
            #expect(kinds.indices.contains(place) && kinds[place] == value.kind, "\(korean)")
        }
    }
}
