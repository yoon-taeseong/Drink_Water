import SwiftUI

@MainActor
final class MenuBar: NSObject, NSPopoverDelegate {
    private let session: Session
    private let scale: ScaleModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()

    private var isMeasuring: Bool { session.place == .menuBar && scale.phase != nil }

    init(session: Session, scale: ScaleModel) {
        self.session = session
        self.scale = scale
        super.init()
        popover.delegate = self
        popover.appearance = NSAppearance(named: .aqua)
        popover.hasFullSizeContent = true
        item.button?.target = self
        item.button?.action = #selector(toggle)
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged), name: .NSCalendarDayChanged, object: nil)
        update()
    }

    private func update() {
        withObservationTracking {
            let store = session.store, today = session.today
            item.button?.image = MenuBarIcon.image(share: store.share(on: today))
            let total = ml(store.total(on: today))
            item.button?.setAccessibilityLabel(
                store.percent(on: today).map { String(localized: "Drinking Water, 오늘 \(total), 목표의 \($0)%") } ?? String(localized: "Drinking Water, 오늘 \(total)")
            )
            popover.behavior = isMeasuring ? .applicationDefined : .transient
        } onChange: { [weak self] in
            Task { @MainActor in self?.update() }
        }
    }

    @objc nonisolated private func dayChanged() {
        Task { @MainActor in session.update(today: .now) }
    }

    @objc private func toggle() {
        guard !isMeasuring else { return }
        guard scale.phase == nil else { return NSApp.activate() }
        if popover.isShown { popover.performClose(nil) } else { open() }
    }

    private func open() {
        guard let button = item.button else { return }
        popover.contentViewController = NSHostingController(rootView: PopoverView(session: session, scale: scale, popover: popover))
        popover.contentSize = Style.popoverSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        if isMeasuring { scale.cancel() }
        popover.contentViewController = nil
    }
}

enum MenuBarIcon {
    @MainActor static func image(share: Double) -> NSImage {
        let image = NSImage(data: Data(svg(share).utf8)) ?? NSImage()
        image.isTemplate = true
        return image
    }

    private static let goldfish = """
    M5.3 7.1C5.1 6.7 5.5 6.4 5.9 6.7L7.6 8.1C8.3 7.1 9.3 6.6 10.4 6.6C11.9 6.6 12.9 7.9 13.2 9.2C12.9 10.5 11.9 11.8 10.4 11.8\
    C9.3 11.8 8.3 11.3 7.6 10.3L5.9 11.7C5.5 12 5.1 11.7 5.3 11.3C5.8 10.5 6 9.9 6 9.2C6 8.5 5.8 7.9 5.3 7.1Z
    """

    private static func svg(_ share: Double) -> String {
        func left(_ y: Double) -> Double { 3.1 + (y - 2) * 0.115 }
        func right(_ y: Double) -> Double { 18 - left(y) }
        let top = 4.4, low = 14.05, gap = 1.75
        let base = "\(left(14)) 14.1Q\(left(15.9)) 15.9 \(left(15.9) + 1.7) 15.9H\(right(15.9) - 1.7)Q\(right(15.9)) 15.9 \(right(14)) 14.1"
        let wall = """
        <path d="M\(left(2)) 2L\(base)L\(right(2)) 2" fill="none" stroke="#000" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
        """
        let water: String
        if share >= 1 {
            water = "<path fill-rule=\"evenodd\" d=\"M\(right(3.4)) 3.4H\(left(3.4))L\(base)Z\(goldfish)\"/>"
        } else if share > 0 {
            let y = min(low - 1.6, low - (low - top) * share), l = left(low) + gap, r = right(low) - gap
            water = """
            <path d="M\(left(y) + gap) \(y)L\(l) \(low - 0.5)Q\(l + 0.1) \(low) \(l + 0.7) \(low)H\(r - 0.7)Q\(r - 0.1) \(low) \(r) \(low - 0.5)L\(right(y) - gap) \(y)Z"/>
            """
        } else {
            water = ""
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"18\" height=\"18\" viewBox=\"0 0 18 18\">\(water)\(wall)</svg>"
    }
}
