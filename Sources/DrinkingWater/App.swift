import SwiftUI

@main
struct DrinkingWaterApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Drinking Water", id: "dots") {
            ContentView(session: delegate.session, scale: delegate.scale)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(Style.windowSize)
        .windowResizability(.contentMinSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = Session(store: Store())
    let scale = ScaleModel()
    private var menuBar: MenuBar?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBar(session: session, scale: scale)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        sender.windows.first { $0.identifier?.rawValue.hasPrefix("dots") == true }?.makeKeyAndOrderFront(nil)
        return true
    }
}
