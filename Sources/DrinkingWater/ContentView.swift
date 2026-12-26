import SwiftUI

struct ContentView: View {
    private enum Popup: Identifiable {
        case calendar, goal, cup(Cup?)

        var id: Int {
            switch self {
            case .calendar: 0
            case .goal: 1
            case .cup: 2
            }
        }
    }

    @State private var session = Session(store: Store())
    @State private var scale = ScaleModel()
    @State private var dots = DotRenderer(space: NSScreen.main?.colorSpace?.cgColorSpace)
    @State private var popup: Popup?
    /// 팝업이 닫힌 뒤에 할 일. 창이 다 닫혀야 키보드가 측정 화면으로 온다.
    @State private var afterPopup: (() -> Void)?
    @State private var notice: String?
    /// 정말 지울지 묻고 있는 컵
    @State private var removing: Cup?
    @State private var newEntry: Date?
    @State private var isDark = false
    @State private var window: NSWindow?
    /// 맥이 최소 높이에 따로 더하는 창 위쪽 줄의 높이. 창이 뜨면 다시 재고, 처음 값은 저장된 창 크기를 되살릴 때 쓰인다.
    @State private var titleHeight: CGFloat = 52
    @State private var monitor: Any?
    @FocusState private var focus: Spot?
    /// Tab으로 옮겨 다니는 중. 창이 뜰 때 저절로 잡힌 초점이 Space를 가져가지 않게 구분한다.
    @State private var usesTab = false
    /// 팝업을 Tab으로 열었는지. 마우스로 열었으면 닫은 뒤의 Space가 다시 측정을 시작한다.
    @State private var openedByTab = false
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var store: Store { session.store }
    private var palette: Palette { isDark ? .mono : .color }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if scale.phase == nil {
                    HomeBar(session: session, focus: $focus, setGoal: { open(.goal) }, weigh: { start(.water) })
                } else {
                    MeasureBar(session: session)
                }
            }
            .padding(.leading, 94)
            .padding(.trailing, Style.margin)
            .frame(height: Style.barHeight)

            DotScreen(
                renderer: dots, scene: scene, weight: { Double(scale.liveWeight) },
                isPaused: activeState == .inactive || popup != nil
            )
            .accessibilityLabel(screenLabel)
            .accessibilityHidden(scale.phase != nil || store.isNew)
            .padding(.horizontal, Style.margin)

            Group {
                if let phase = scale.phase {
                    MeasurePanel(phase: phase, session: session) { Double(scale.liveWeight) }.padding(.top, 12)
                } else {
                    HomeDeck(
                        session: session, focus: $focus, showsRing: usesTab, newEntry: newEntry,
                        addCup: { open(.cup(nil)) }, editCup: { open(.cup($0)) }, removeCup: askToRemove, openCalendar: { open(.calendar) }
                    )
                    .padding(.top, 8)
                }
            }
            .padding([.horizontal, .bottom], Style.margin)
            .frame(height: Style.bottomHeight)
        }
        .focusEffectDisabled(!usesTab)
        .frame(minWidth: Style.windowMinSize.width, minHeight: Style.windowMinSize.height - titleHeight)
        .background(palette.body)
        .ignoresSafeArea()
        .background(WindowReader(window: $window))
        .sheet(item: $popup, onDismiss: {
            usesTab = openedByTab
            afterPopup?()
            afterPopup = nil
        }) { popup in
            sheet(popup).focusEffectDisabled(!usesTab).preferredColorScheme(.light)
        }
        .alert(notice ?? "", isPresented: Binding { notice != nil } set: { if !$0 { notice = nil } }) {
            Button("확인") {}
        }
        .alert("이 컵을 삭제할까요?", isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, presenting: removing) { cup in
            Button("삭제", role: .destructive) { store.remove(cup) }
            Button("취소", role: .cancel) {}
        } message: { cup in
            Text("\(cup.subject) 지워집니다. 마신 물 기록은 그대로 남습니다.")
        }
        .environment(\.palette, palette)
        .preferredColorScheme(.light) // 흑백도 바탕이 밝다. 시스템의 다크 모드는 색을 고르는 데만 쓴다.
        .onReceive(NSApplication.shared.publisher(for: \.effectiveAppearance)) {
            isDark = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            session.update(today: .now)
        }
        .onChange(of: scale.phase) { _, phase in
            setWindowButtons(hidden: phase != nil)
            guard let phase else { return }
            let text = MeasureText(phase, session)
            AccessibilityNotification.Announcement("\(text.title). \(text.detail)").post()
        }
        .onChange(of: window) { titleHeight = window.map { $0.frame.height - $0.contentLayoutRect.height } ?? titleHeight }
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
                MainActor.assumeIsolated { handle(event) } ? nil : event
            }
            if store.unreadable { notice = Self.unreadable }
        }
        .onDisappear {
            scale.cancel()
            setWindowButtons(hidden: false)
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    // MARK: 점 화면

    private var scene: DotRenderer.Scene {
        switch scale.phase {
        case nil:
            guard !store.isNew else { return .blank }
            return .tank(day: Days.key(session.day), total: store.total(on: session.day), goal: store.goal(on: session.day))
        case .finger: return .finger
        case .cup: return .cup(empty: session.target == .water ? store.cup?.weight : nil)
        case .done(let weight):
            guard session.target == .water, let cup = store.cup else { return .result(grams(Double(weight)), water: 0) }
            let water = max(0, Double(weight) - cup.weight)
            return .result(ml(Int(water.rounded())), water: water)
        case .failed: return .failed
        }
    }

    private var screenLabel: String {
        guard store.goal(on: session.day) != nil else { return "빈 어항" }
        return "어항에 물이 \(min(100, Int(store.share(on: session.day) * 100)))% 찼습니다"
    }

    // MARK: 팝업

    private static let unreadable = "저장된 값을 읽지 못했습니다. 기록을 잃지 않도록 새로 저장하지 않습니다."

    private func open(_ popup: Popup) {
        if store.unreadable, popup.id != Popup.calendar.id { return notice = Self.unreadable }
        openedByTab = usesTab
        self.popup = popup
    }

    private func askToRemove(_ cup: Cup) {
        if store.unreadable { notice = Self.unreadable } else { removing = cup }
    }

    @ViewBuilder
    private func sheet(_ popup: Popup) -> some View {
        switch popup {
        case .calendar:
            let size = window?.contentLayoutRect.size ?? Style.windowSize // 팝업은 창 위쪽 줄 아래에서 시작한다
            CalendarView(session: session, showsRing: usesTab && focus == .calendar)
                .frame(width: min(Style.calendarSize.width, size.width - 24), height: min(Style.calendarSize.height, size.height - 8))
        case .goal:
            GoalForm(goal: store.goal(on: session.today)) { goal in
                afterPopup = { pour { store.setGoal(goal) } }
            }
        case .cup(let cup):
            CupForm(cup: cup, cups: store.cups, submit: { edited in
                if cup == nil { afterPopup = { start(.cup(edited)) } } else { store.save(edited) }
            }, remove: cup.map { cup in { afterPopup = { askToRemove(cup) } } })
        }
    }

    // MARK: 동작

    private func start(_ target: Session.Target) {
        guard !store.unreadable else { return notice = Self.unreadable }
        session.target = target
        usesTab = false
        scale.start()
        if scale.trackpadMissing { notice = "내장 트랙패드를 찾지 못했습니다." }
    }

    private func save(_ weight: Double) {
        guard session.canSave(weight) else { return }
        if session.target == .water {
            pour { session.save(weight) }
            newEntry = store.entries.last?.date
        } else {
            session.save(weight)
        }
        scale.cancel()
    }

    /// 오늘 기록이나 목표를 바꾸고, 물이 바뀐 만큼 차오르게 한다.
    private func pour(_ change: () -> Void) {
        let now = Date.now, share = store.share(on: now), total = store.total(on: now)
        change()
        guard !reduceMotion else { return }
        dots.startPour(on: Days.key(now), from: share, was: total, to: store.share(on: now))
    }

    private func setWindowButtons(hidden: Bool) {
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window?.standardWindowButton(button)?.isHidden = hidden
        }
    }

    /// 키와 클릭을 처리하고, 처리했으면 true를 돌려준다.
    private func handle(_ event: NSEvent) -> Bool {
        guard let phase = scale.phase else { return handleHome(event) }
        // 재는 동안에는 컵 무게로 눌린 클릭을 모두 버린다.
        guard event.type == .keyDown else { return true }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        if event.isARepeat { return true }
        switch (event.keyCode, phase) {
        case (53, _): // Esc
            scale.cancel()
        case (49, .done), (49, .failed): // Space
            scale.start()
        case (36, .done(let weight)), (76, .done(let weight)): // Return, Enter
            save(Double(weight))
        default:
            break
        }
        return true
    }

    /// Space는 고른 컵으로, 숫자 키는 그 번호의 컵으로 잰다. 팝업이 열려 있거나 Tab으로 버튼에 가 있으면 넘긴다.
    private func handleHome(_ event: NSEvent) -> Bool {
        if event.type != .keyDown { usesTab = false } else if event.keyCode == 48 { usesTab = true } // Tab
        guard event.type == .keyDown, event.window === window, window?.attachedSheet == nil, popup == nil, notice == nil, removing == nil else { return false }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isOnButton = usesTab && focus != nil && focus != .cups
        let number = event.characters.flatMap(Int.init) ?? 0
        if event.keyCode == 49, !isOnButton { // Space
            if !event.isARepeat { if store.cups.isEmpty { open(.cup(nil)) } else { start(.water) } }
        } else if store.cups.indices.contains(number - 1), number <= 9 {
            if !event.isARepeat {
                store.select(store.cups[number - 1])
                start(.water)
            }
        } else {
            return [36, 76].contains(event.keyCode) && !usesTab // Return, Enter
        }
        return true
    }
}

private struct WindowReader: NSViewRepresentable {
    @Binding var window: NSWindow?

    final class Reader: NSView {
        var found: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            // 빈 도구 막대가 있으면 창 버튼이 위쪽 줄의 가운데로 내려온다.
            window?.toolbar = NSToolbar()
            window?.toolbarStyle = .unified
            found?(window)
        }
    }

    func makeNSView(context: Context) -> Reader {
        let view = Reader()
        view.found = { window in Task { @MainActor in self.window = window } }
        return view
    }

    func updateNSView(_ view: Reader, context: Context) {}
}
