import SwiftUI

@main
struct DrinkingWaterApp: App {
    var body: some Scene {
        // 첫 버전의 id는 "main"이었다. 그대로 쓰면 저장된 420×480 창 크기를 되살린다.
        Window("Drinking Water", id: "dots") {
            ContentView()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(Style.windowSize)
        .windowResizability(.contentMinSize)
    }
}
