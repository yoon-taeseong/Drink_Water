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

    let session: Session
    let scale: ScaleModel
    @State private var dots = DotRenderer()
    @State private var popup: Popup?
    /// 팝업이 닫힌 뒤에 할 일. 창이 다 닫혀야 키보드가 측정 화면으로 온다.
    @State private var afterPopup: (() -> Void)?
    @State private var notice: String?
    /// 정말 지울지 묻고 있는 컵
    @State private var removing: Cup?
    @State private var newEntry: Date?
    // 첫 실행
    /// 판 안에서 적고 있는 컵. 재다가 취소해도 남는다.
    @State private var draft = CupForm.newCup([])
    @State private var isNaming = false
    /// 판 안에서 쓰고 있는 목표
    @State private var goalText = ""
    /// 이 창에서 방금 다음 단계로 넘어왔다. 앱을 열었거나 재다가 취소했을 때와 달리 새 화면이 움직이며 들어온다.
    @State private var hasMoved = false
    @State private var showsTip = false
    @State private var tipTimer: Task<Void, Never>?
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
    /// 이 창에서 재고 있을 때만 있다. 메뉴 막대에서 재는 동안에는 nil이다.
    private var phase: Weighing.Phase? { session.place == .window ? scale.phase : nil }
    /// 손가락이나 컵을 기다리는 중. 다른 앱이 앞에 있어도 측정은 이어지므로 점 화면도 멈추지 않는다.
    private var isWeighing: Bool {
        switch phase {
        case .finger, .cup: true
        case .done, .failed, nil: false
        }
    }
    private var step: Store.Step { session.step }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if phase == nil {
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
                isPaused: popup != nil || activeState == .inactive && !isWeighing, window: { window }
            )
            .accessibilityLabel(screenLabel)
            .accessibilityHidden(phase != nil || (step == .cup ? isNaming : store.isNew))
            .padding(.horizontal, Style.margin)

            Group {
                if let phase {
                    MeasurePanel(phase: phase, session: session) { Double(scale.liveWeight) }.padding(.top, 12)
                } else if step == .cup || step == .goal {
                    GuidePanel(
                        session: session, trackpadMissing: scale.trackpadMissing, focus: $focus, slides: hasMoved,
                        cup: $draft, isNaming: $isNaming, goal: $goalText, weigh: weighDraft, setGoal: setFirstGoal, skipGoal: skipGoal
                    )
                    .padding(.top, 12)
                } else {
                    HomeDeck(
                        session: session, focus: $focus, showsRing: usesTab, newEntry: newEntry,
                        rises: hasMoved, showsTip: showsTip, closeTip: closeTip,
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
            Text("\"\(cup.name)\"\(cup.particle) 지워집니다. 마신 물 기록은 그대로 남습니다.")
        }
        .environment(\.palette, palette)
        .preferredColorScheme(.light) // 흑백도 바탕이 밝다. 시스템의 다크 모드는 색을 고르는 데만 쓴다.
        .onReceive(NSApplication.shared.publisher(for: \.effectiveAppearance)) {
            isDark = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
        .onChange(of: phase) { _, phase in
            setWindowButtons(hidden: phase != nil)
            if let phase { MeasureText(phase, session).announce() }
        }
        .onChange(of: scale.phase) { _, phase in
            if phase != nil { closeTip() } // 메뉴 막대에서 재기 시작해도 닫는다
        }
        .onChange(of: step, initial: true) { _, step in
            if step == .cup { scale.checkTrackpad() }
        }
        .onChange(of: session.wantsCup, initial: true) { _, wantsCup in
            guard wantsCup else { return }
            session.wantsCup = false
            addCup()
        }
        .onChange(of: window) { titleHeight = window.map { $0.frame.height - $0.contentLayoutRect.height } ?? titleHeight }
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
                MainActor.assumeIsolated { handle(event) } ? nil : event
            }
            if store.unreadable { notice = Self.unreadable }
        }
        // 창을 닫아도 앱이 남고 onDisappear는 불리지 않는다. 취소하지 않으면 메뉴 막대에서도 잴 수 없다.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) {
            if $0.object as? NSWindow === window, phase != nil { scale.cancel() }
        }
        .onDisappear {
            if phase != nil { scale.cancel() }
            setWindowButtons(hidden: false)
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    // MARK: 점 화면

    private var scene: DotRenderer.Scene {
        if let phase { return .init(phase, session) }
        if step == .cup {
            var cup = draft
            cup.name = CupForm.trimmed(cup.name)
            return isNaming ? .mine(cup) : .demo(still: reduceMotion || scale.trackpadMissing)
        }
        guard !store.isNew else { return .blank }
        // 목표 단계에서는 쓰고 있는 목표를 미리 보여 준다.
        let goal = step == .goal ? GoalFields.goal(goalText) : store.goal(on: session.day)
        return .tank(day: Days.key(session.day), total: store.total(on: session.day), goal: goal)
    }

    private var screenLabel: String {
        if step == .cup {
            return String(localized: "재는 방법 예시. 트랙패드에 손가락 하나를 대고, 그대로 둔 채 컵을 올리면 컵 무게를 빼고 물만 셉니다. 목표를 정하면 마신 만큼 어항에 물이 찹니다.")
        }
        return store.percent(on: session.day).map { String(localized: "어항에 물이 \($0)% 찼습니다") } ?? String(localized: "빈 어항")
    }

    // MARK: 팝업

    static let unreadable = String(localized: "저장된 값을 읽지 못했습니다. 기록을 잃지 않도록 새로 저장하지 않습니다.")
    static let trackpadMissing = String(localized: "내장 트랙패드를 찾지 못했습니다.")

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

    /// 첫 실행의 1단계에서는 창을 띄우지 않고 판 안에서 컵 정보를 받는다.
    private func addCup() {
        guard step == .cup else { return open(.cup(nil)) }
        scale.checkTrackpad() // 창이 뜨자마자 불리면 아직 확인하기 전이다
        if !scale.trackpadMissing { isNaming = true }
    }

    private func weighDraft() {
        draft.name = CupForm.trimmed(draft.name)
        start(.cup(draft))
    }

    private func setFirstGoal() {
        guard let goal = GoalFields.goal(goalText) else { return }
        pour { store.setGoal(goal) }
        leaveGoal()
    }

    private func skipGoal() {
        store.skipGoal()
        leaveGoal()
    }

    private func leaveGoal() {
        usesTab = false // 판의 버튼이 사라졌으니 다음 Space는 측정을 시작한다
        hasMoved = true
    }

    private func closeTip() {
        tipTimer?.cancel()
        showsTip = false
    }

    private func start(_ target: Session.Target) {
        guard scale.phase == nil else { return } // 메뉴 막대에서 재고 있다
        guard !store.unreadable else { return notice = Self.unreadable }
        isNaming = false
        hasMoved = false
        session.target = target
        session.place = .window
        usesTab = false
        scale.start()
        if scale.trackpadMissing { notice = Self.trackpadMissing }
    }

    private func save(_ weight: Double) {
        guard session.canSave(weight) else { return }
        if session.target == .water {
            let isFirst = store.entries.isEmpty
            pour { session.save(weight) }
            newEntry = store.entries.last?.date
            if isFirst {
                tipTimer = Task {
                    if !reduceMotion { try? await Task.sleep(for: .seconds(2.4)) } // 물이 다 찬 뒤
                    if !Task.isCancelled { showsTip = true }
                }
            }
        } else {
            session.save(weight)
            hasMoved = step == .goal
        }
        scale.cancel()
    }

    /// 오늘 기록이나 목표를 바꾸고, 물이 바뀐 만큼 차오르게 한다. 아직 마신 물이 없으면 비를 내리지 않는다.
    private func pour(_ change: () -> Void) {
        let now = Date.now, share = store.share(on: now), total = store.total(on: now)
        change()
        guard !reduceMotion, store.total(on: now) > 0 else { return }
        dots.startPour(on: Days.key(now), from: share, was: total, to: store.share(on: now))
    }

    private func setWindowButtons(hidden: Bool) {
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window?.standardWindowButton(button)?.isHidden = hidden
        }
    }

    /// 키와 클릭을 처리하고, 처리했으면 true를 돌려준다.
    private func handle(_ event: NSEvent) -> Bool {
        guard scale.phase != nil else { return handleHome(event) }
        guard phase != nil else { return false }
        // 재는 동안의 클릭은 모두 버려져서, 다른 앱에 갔다가 돌아와도 이 창이 키 창이 되지 않을 수 있다. 그대로 두면 저장한 뒤에도 점 화면이 멈춘다.
        window?.makeKey()
        return scale.handle(event, save: save)
    }

    /// Space는 고른 컵으로, 숫자 키는 그 번호의 컵으로 잰다. 팝업이 열려 있거나 Tab으로 버튼에 가 있으면 넘긴다.
    private func handleHome(_ event: NSEvent) -> Bool {
        guard event.window === window || popup != nil else { return false } // 메뉴 막대의 팝오버에서 누른 것이다
        if event.type != .keyDown { usesTab = false } else if event.keyCode == 48 { usesTab = true } // Tab
        guard event.type == .keyDown, window?.attachedSheet == nil, popup == nil, notice == nil, removing == nil else { return false }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        // 첫 실행의 판에서 입력하는 동안에는 키를 넘긴다.
        if step == .goal { return event.keyCode == 53 } // Esc로는 넘어가지 않는다. 건너뛰려면 버튼을 누른다.
        if step == .cup, isNaming {
            if event.keyCode == 53 { isNaming = false }
            return event.keyCode == 53
        }
        if showsTip, event.keyCode == 53 {
            showsTip = false
            return true
        }
        let isOnButton = usesTab && focus != nil && focus != .cups
        let number = event.characters.flatMap(Int.init) ?? 0
        if event.keyCode == 49, !isOnButton { // Space
            if !event.isARepeat { if store.cups.isEmpty { addCup() } else { start(.water) } }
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
