import SwiftUI

/// 메뉴 막대에서 여는 작은 창. 열 때마다 새로 만들고, 늘 오늘만 보여 준다.
struct PopoverView: View {
    let session: Session
    let scale: ScaleModel
    let popover: NSPopover

    @State private var dots = DotRenderer(pitch: Style.popoverDotPitch)
    @State private var newEntry: Date?
    @State private var isDark = false
    @State private var monitor: Any?
    @FocusState private var focus: Spot?
    /// Tab으로 옮겨 다니는 중
    @State private var usesTab = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    private var store: Store { session.store }
    private var today: Date { session.today }
    private var palette: Palette { isDark ? .mono : .color }
    private var phase: Weighing.Phase? { session.place == .menuBar ? scale.phase : nil }
    private var window: NSWindow? { popover.contentViewController?.view.window }

    var body: some View {
        Group {
            if let phase { measuring(phase) } else { home }
        }
        // 두 화면의 크기가 같아야 커서가 창 밖에 남지 않는다. 남으면 컵 무게로 눌린 클릭이 다른 앱에 간다.
        .frame(width: Style.popoverSize.width, height: Style.popoverSize.height, alignment: .top)
        .font(.system(size: 13))
        .foregroundStyle(palette.text)
        .background(palette.body)
        .focusEffectDisabled(!usesTab)
        .environment(\.palette, palette)
        .preferredColorScheme(.light)
        .onReceive(NSApplication.shared.publisher(for: \.effectiveAppearance)) {
            isDark = $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
        .onChange(of: phase) { _, phase in
            if let phase { MeasureText(phase, session).announce() }
        }
        .onAppear {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
                MainActor.assumeIsolated { handle(event) } ? nil : event
            }
        }
        .onDisappear {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    // MARK: 평소

    private var home: some View {
        VStack(spacing: 0) {
            if store.isNew, notice == nil {
                screen(.blank, height: 96).padding(.top, 14)
                Note(title: String(localized: "먼저 빈 컵의 무게를 등록하세요."), detail: String(localized: "한 번만 등록하면, 다음부터는 물 무게만 계산합니다."))
                    .padding(.horizontal, 2)
                    .frame(maxHeight: .infinity, alignment: .top)
            } else {
                summary.frame(height: 42).padding(.top, 10)
                screen(.strip(day: Days.key(today), total: store.total(on: today), goal: store.goal(on: today)), height: 48)
                records.frame(height: 114).padding(.vertical, 10)
            }
            HStack(spacing: 8) {
                if let cup = store.cup {
                    CupPick(store: store, cup: cup)
                        .focused($focus, equals: .cups)
                    Button("물 떠왔어요 (Space)", action: start)
                        .buttonStyle(KeyButton(kind: .wide))
                        .tabStop(start)
                        .focused($focus, equals: .water)
                } else {
                    Button("앱에서 컵 등록 (Space)", action: register)
                        .buttonStyle(KeyButton(kind: .wide))
                        .tabStop(register)
                        .focused($focus, equals: .register)
                }
            }
            .disabled(store.unreadable)
            .opacity(store.unreadable ? 0.4 : 1)
            HStack {
                Button("앱 열기", action: openApp)
                    .tabStop(radius: 6, openApp)
                    .focused($focus, equals: .app)
                Spacer()
                Button { NSApp.terminate(nil) } label: {
                    HStack(spacing: 6) { Text("종료"); Text("⌘Q").foregroundStyle(palette.secondaryText) }
                }
                .tabStop(radius: 6) { NSApp.terminate(nil) }
                .focused($focus, equals: .quit)
            }
            .buttonStyle(FootButton())
            .padding(.horizontal, 8)
            .frame(height: 36)
            .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.1)).frame(height: 1) }
            .padding(.horizontal, -14)
            .padding(.top, 12)
        }
        .padding(.horizontal, 14)
    }

    private var summary: some View {
        let total = store.total(on: today)
        let left = store.goal(on: today).map { total >= $0 ? String(localized: "목표를 채웠습니다.") : String(localized: "목표까지 \(ml($0 - total))") } ?? String(localized: "목표 없음")
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ml(total)).font(.system(size: 32, weight: .bold)).tracking(-0.64).monospacedDigit()
            Spacer(minLength: 0)
            Text(left).foregroundStyle(palette.secondaryText)
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "오늘 마신 물") + " \(ml(total)). \(left)")
        .accessibilityAddTraits(.isStaticText)
    }

    /// 앱 창에서는 알림으로 띄우는 말
    private var notice: String? {
        store.unreadable ? ContentView.unreadable : scale.trackpadMissing ? ContentView.trackpadMissing : nil
    }

    private var records: some View {
        let entries = store.entries(on: today)
        return Group {
            if let notice {
                Note(title: notice).padding(.horizontal, 12)
            } else if entries.isEmpty {
                Note(title: String(localized: "오늘 기록이 없습니다."), detail: String(localized: "물을 새로 떠오면 Space를 누르고 컵을 재세요.")).padding(.horizontal, 12)
            } else {
                EntryList(entries: entries, newEntry: newEntry, isSmall: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .modifier(Panel())
    }

    private func screen(_ scene: DotRenderer.Scene, height: CGFloat) -> some View {
        DotScreen(renderer: dots, scene: scene, weight: { Double(scale.liveWeight) }, isPaused: false, window: { window })
            .frame(height: height)
            .accessibilityHidden(true)
    }

    // MARK: 재는 동안

    /// 컵 무게로 클릭이 눌릴 수 있어 누를 것을 두지 않는다.
    private func measuring(_ phase: Weighing.Phase) -> some View {
        let text = MeasureText(phase, session)
        let (step, name): (Int?, LocalizedStringKey) = switch phase {
        case .finger: (0, "손가락 대기")
        case .cup: (1, "컵 올리기")
        case .done: (2, "결과 확인")
        case .failed: (nil, "측정 실패")
        }
        let canSave = if case .done(let weight) = phase { session.canSave(Double(weight)) } else { false }
        return VStack(alignment: .leading, spacing: 0) {
            screen(.init(phase, session), height: 96)
            HStack(spacing: 6) {
                ForEach(0..<3) { Lamp(isOn: $0 == step) }
                Text(name).font(.system(size: 12, weight: .semibold))
                Spacer()
                if let cup = store.cup {
                    Badge(color: cup.color, icon: cup.icon, size: 18, radius: 5)
                    Text(cup.name).font(.system(size: 12)).foregroundStyle(palette.secondaryText).lineLimit(1)
                }
            }
            .frame(height: 22)
            .padding(.top, 10)
            .accessibilityElement(children: .combine)
            Text(text.title)
                .font(.system(size: canSave ? 24 : 18, weight: .bold)).tracking(-0.4)
                .padding(.top, 10)
                .accessibilityAddTraits(.isHeader)
            Text(text.detail).foregroundStyle(palette.secondaryText).padding(.top, 3)
            Spacer(minLength: 0)
            KeyHints(phase: phase, session: session, isSmall: true).frame(height: 46)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
    }

    // MARK: 동작

    private func start() {
        guard scale.phase == nil, !store.unreadable else { return }
        newEntry = nil
        usesTab = false
        session.target = .water
        session.place = .menuBar
        scale.start()
    }

    private func save(_ weight: Double) {
        guard session.canSave(weight) else { return }
        let now = Date.now, share = store.share(on: now), total = store.total(on: now)
        session.save(weight, at: now)
        if !reduceMotion { dots.startPour(on: Days.key(now), from: share, was: total, to: store.share(on: now)) }
        newEntry = now
        scale.cancel()
    }

    private func openApp() {
        popover.performClose(nil)
        openWindow(id: "dots")
        NSApp.activate()
    }

    private func register() {
        guard !store.unreadable else { return }
        session.wantsCup = true
        openApp()
    }

    /// 키와 클릭을 처리하고, 처리했으면 true를 돌려준다.
    private func handle(_ event: NSEvent) -> Bool {
        if phase != nil {
            // 바깥이 눌려 키를 받지 못하게 됐으면, 이 창을 누를 때 되찾는다.
            if event.type != .keyDown { window?.makeKey() }
            return scale.handle(event, save: save)
        }
        guard scale.phase == nil, let window, event.window === window else { return false }
        if event.type != .keyDown { usesTab = false } else if event.keyCode == 48 { usesTab = true } // Tab
        guard event.type == .keyDown else { return false }
        guard event.modifierFlags.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isOnButton = usesTab && focus != nil && focus != .cups
        let number = event.characters.flatMap(Int.init) ?? 0
        if event.keyCode == 53 { // Esc
            popover.performClose(nil)
        } else if event.keyCode == 49, !isOnButton { // Space
            if !event.isARepeat { if store.cups.isEmpty { register() } else { start() } }
        } else if store.cups.indices.contains(number - 1), number <= 9 {
            if !event.isARepeat {
                store.select(store.cups[number - 1])
                start()
            }
        } else {
            return [36, 76].contains(event.keyCode) && !usesTab // Return, Enter
        }
        return true
    }
}

private struct Note: View {
    let title: String
    var detail = ""
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 14, weight: .bold)).foregroundStyle(palette.text)
            if !detail.isEmpty { Text(detail).foregroundStyle(palette.secondaryText) }
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 컵 고르기. Tab으로 가 있으면 화살표로도 고른다.
private struct CupPick: View {
    let store: Store
    let cup: Cup
    @Environment(\.palette) private var palette

    var body: some View {
        Menu {
            Picker("컵", selection: Binding { cup.id } set: { id in store.cups.first { $0.id == id }.map(store.select) }) {
                ForEach(store.cups) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Badge(color: cup.color, icon: cup.icon, size: 20, radius: 6)
                Text(cup.name).font(.system(size: 12)).foregroundStyle(palette.text).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .medium)).foregroundStyle(palette.text)
            }
            .padding(.leading, 7)
            .padding(.trailing, 8)
            .frame(width: 116, height: 36)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(palette.panel.shadow(.inner(color: .white, radius: 0, y: 1)))
                    .shadow(color: .black.opacity(0.15), radius: 0, y: 2)
            }
            .contentShape(.rect(cornerRadius: 8))
        }
        .menuStyle(.button)
        .buttonStyle(BareButton())
        .menuIndicator(.hidden)
        .help(cup.name)
        .focusable(false)
        .contentShape(.focusEffect, .rect(cornerRadius: 8))
        .arrowPick(columns: 1, count: store.cups.count, index: store.cups.firstIndex(of: cup) ?? 0) { store.select(store.cups[$0]) }
        .accessibilityLabel("컵")
        .accessibilityValue(cup.name)
    }
}

private struct FootButton: ButtonStyle {
    @Environment(\.palette) private var palette
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12))
            .foregroundStyle(palette.text)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(.black.opacity(configuration.isPressed ? 0.17 : hovering ? 0.1 : 0), in: .rect(cornerRadius: 6))
            .contentShape(.rect(cornerRadius: 6))
            .onHover { hovering = $0 }
    }
}
