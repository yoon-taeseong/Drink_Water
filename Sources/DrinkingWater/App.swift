import SwiftUI

@main
struct DrinkingWaterApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        // 첫 버전의 id는 "main"이었다. 그대로 쓰면 저장된 420×480 창 크기를 되살린다.
        Window("Drinking Water", id: "dots") {
            ContentView(session: delegate.session, scale: delegate.scale)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(Style.windowSize)
        .windowResizability(.contentMinSize)
    }
}

/// 앱 창과 메뉴 막대가 함께 쓰는 것을 갖고 있다. 앱 창을 닫아도 남는다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = Session(store: Store())
    let scale = ScaleModel()
    private var menuBar: MenuBar?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBar(session: session, scale: scale)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Dock 아이콘을 누르면 닫힌 앱 창을 다시 연다. 저절로는 열리지 않는다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        sender.windows.first { $0.identifier?.rawValue.hasPrefix("dots") == true }?.makeKeyAndOrderFront(nil)
        return true
    }
}
