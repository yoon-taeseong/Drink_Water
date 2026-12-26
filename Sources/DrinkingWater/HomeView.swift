import SwiftUI

/// 키보드로 옮겨 다니는 자리
enum Spot: Hashable { case today, goal, water, cups, add, register, calendar, app, quit, back, submit, tip }

struct HomeBar: View {
    let session: Session
    let focus: FocusState<Spot?>.Binding
    let setGoal: () -> Void
    let weigh: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            Text(date)
                .font(.system(size: 16, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(palette.text)
                .accessibilityAddTraits(.isHeader)
            if !session.isToday {
                Button("오늘로 돌아가기") { session.show(session.today) }
                    .buttonStyle(KeyButton(kind: .small))
                    .tabStop { session.show(session.today) }
                    .focused(focus, equals: .today)
                    .padding(.leading, 4)
            }
            Spacer()
            if !session.store.isNew, session.isToday, session.step != .goal {
                Button("목표 정하기", action: setGoal)
                    .buttonStyle(KeyButton(kind: .secondary))
                    .tabStop(setGoal)
                    .focused(focus, equals: .goal)
            }
            if !session.store.cups.isEmpty, session.step != .goal {
                Button("물 떠왔어요 (Space)", action: weigh)
                    .buttonStyle(KeyButton())
                    .tabStop(weigh)
                    .focused(focus, equals: .water)
            }
        }
    }

    private var date: String {
        guard Days.isKorean else { return session.day.formatted(Days.style.year().month(.abbreviated).day()) }
        let c = Days.calendar.dateComponents([.year, .month, .day], from: session.day)
        return "\(c.year!). \(c.month!). \(c.day!)"
    }
}

struct HomeDeck: View {
    let session: Session
    let focus: FocusState<Spot?>.Binding
    /// Tab으로 옮겨 다닐 때만 고른 컵에 테두리를 보여 준다.
    let showsRing: Bool
    /// 방금 저장해서 위에서 내려올 기록의 시각
    let newEntry: Date?
    /// 첫 실행의 목표 단계에서 막 넘어와서 아래에서 올라온다.
    let rises: Bool
    /// 메뉴 막대에서도 잴 수 있다는 안내
    let showsTip: Bool
    let closeTip: () -> Void
    let addCup: () -> Void
    let editCup: (Cup) -> Void
    let removeCup: (Cup) -> Void
    let openCalendar: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        let entries = session.store.entries(on: session.day)
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                if !session.store.isNew {
                    summary(isEmpty: entries.isEmpty).frame(width: 216, alignment: .leading)
                    DayStrip(entries: entries)
                }
            }
            .frame(height: 44)
            .modifier(rise(0))
            HStack(spacing: 12) {
                CupKeys(store: session.store, focus: focus, showsRing: showsRing, add: addCup, edit: editCup, remove: removeCup).frame(width: 216)
                    .modifier(rise(0.06))
                Group {
                    if !entries.isEmpty {
                        VStack(spacing: 0) {
                            EntryList(entries: entries, newEntry: newEntry)
                            if showsTip { tip }
                        }
                    } else if session.store.cups.isEmpty { firstRun } else { empty }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .modifier(Panel())
                .modifier(rise(0.18))
                MiniCalendar(session: session, open: openCalendar)
                    .focused(focus, equals: .calendar)
                    .disabled(session.step == .water) // 아직 볼 기록이 없다
                    .frame(width: 196)
                    .modifier(rise(0.36))
            }
            .frame(height: 196)
        }
    }

    private func rise(_ delay: Double) -> Arrive {
        Arrive(isOn: rises, y: 26, animation: .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.46).delay(delay))
    }

    private var tip: some View {
        HStack(spacing: 0) {
            Image(nsImage: MenuBarIcon.image(share: 0.45)).resizable().frame(width: 22, height: 22).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.tipTitle).fontWeight(.bold)
                Text(Self.tipDetail).foregroundStyle(palette.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(action: closeTip) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).frame(width: 24, height: 24).contentShape(.rect(cornerRadius: 7))
            }
            .buttonStyle(BareButton())
            .tabStop(radius: 7, closeTip)
            .focused(focus, equals: .tip)
            .accessibilityLabel("안내 닫기")
        }
        .font(.system(size: 12))
        .foregroundStyle(palette.text)
        .padding(EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 8))
        .background(palette.gray, in: .rect(cornerRadius: 9))
        .padding(EdgeInsets(top: 0, leading: 10, bottom: 6, trailing: 10))
        .modifier(Arrive(isOn: true, y: -8, animation: .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.35)))
        .onAppear { AccessibilityNotification.Announcement("\(Self.tipTitle) \(Self.tipDetail)").post() }
    }

    private static let tipTitle = String(localized: "메뉴 막대에서도 잴 수 있습니다.")
    private static let tipDetail = String(localized: "창을 닫아도 앱은 켜져 있습니다.")

    private func summary(isEmpty: Bool) -> some View {
        let day = session.day, total = session.store.total(on: day), isToday = session.isToday
        let detail: String = if let goal = session.store.goal(on: day) {
            if !isToday, isEmpty { "" } else if total >= goal { String(localized: "목표를 채웠습니다.") }
            else if isToday { String(localized: "목표까지 \(ml(goal - total))") } else { String(localized: "목표까지 \(ml(goal - total)) 모자랐습니다.") }
        } else {
            isToday ? String(localized: "목표를 정하면 어항에 물이 찹니다.") : String(localized: "목표를 정하기 전의 날입니다.")
        }
        let title = isToday ? String(localized: "오늘 마신 물") : String(localized: "이날 마신 물")
        return VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.text)
            if !detail.isEmpty { Text(detail).foregroundStyle(palette.secondaryText) }
        }
        .font(.system(size: 13))
        .padding(.leading, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(ml(total)). \(detail)")
        .accessibilityAddTraits(.isStaticText)
    }

    private var firstRun: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("먼저 빈 컵의 무게를 등록하세요.").font(.system(size: 14, weight: .bold)).foregroundStyle(palette.text)
            Text("한 번만 등록하면, 다음부터는 물 무게만 계산합니다.").foregroundStyle(palette.secondaryText)
            Button("컵 등록 (Space)", action: addCup)
                .buttonStyle(KeyButton())
                .tabStop(addCup)
                .focused(focus, equals: .register)
                .padding(.top, 10)
        }
        .font(.system(size: 13))
        .padding(EdgeInsets(top: 18, leading: 16, bottom: 18, trailing: 16))
    }

    private var empty: some View {
        let isFirst = session.step == .water
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                if isFirst { StepNumber(number: 3, isOn: true) }
                Text(isFirst ? "이제 첫 물을 재 보세요." : session.isToday ? "오늘 기록이 없습니다." : "이날은 기록이 없습니다.")
                    .font(.system(size: 14, weight: .bold)).foregroundStyle(palette.text)
            }
            if session.isToday {
                Text(isFirst ? "컵에 물을 떠와서 바닥을 닦고, Space를 누르세요." : "물을 새로 떠오면 Space를 누르고 컵을 재세요.")
                    .foregroundStyle(palette.secondaryText)
                    .padding(.leading, isFirst ? 32 : 0)
            }
        }
        .font(.system(size: 13))
        .padding(EdgeInsets(top: 18, leading: 16, bottom: 18, trailing: 16))
    }
}

/// 하루 띠: 언제 마셨는지. 점 하나가 약 80ml이고 다섯 개까지 쌓인다. 같은 칸의 기록은 더한다.
private struct DayStrip: View {
    let entries: [Store.Entry]
    @Environment(\.palette) private var palette
    private static let hours = [String(localized: "0시"), String(localized: "6시"), String(localized: "12시"), String(localized: "18시"), String(localized: "24시")]

    var body: some View {
        VStack(spacing: 1) {
            Canvas { context, size in
                let count = Int(size.width / Style.dotPitch), pitch = size.width / CGFloat(count)
                var amounts = Array(repeating: 0.0, count: count)
                for entry in entries {
                    let time = Days.calendar.dateComponents([.hour, .minute], from: entry.date)
                    amounts[min(count - 1, (time.hour! * 60 + time.minute!) * count / 1440)] += entry.ml
                }
                var off = Path(), on = Path()
                for (column, amount) in amounts.enumerated() {
                    let lit = amount > 0 ? max(1, min(5, Int((amount / 80).rounded()))) : 0
                    for row in 0..<5 {
                        let radius = row < lit ? 2.3 : 1.1, x = (CGFloat(column) + 0.5) * pitch, y = 24 - CGFloat(row) * Style.dotPitch
                        let dot = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                        if row < lit { on.addEllipse(in: dot) } else { off.addEllipse(in: dot) }
                    }
                }
                context.fill(off, with: .style(palette.dotOff))
                context.fill(off, with: .style(palette.text.opacity(0.1)))
                context.fill(on, with: .style(palette.water))
            }
            .frame(height: 27)
            HStack(spacing: 0) {
                ForEach(0..<5) { index in
                    Text(Self.hours[index])
                    if index < 4 { Spacer(minLength: 0) }
                }
            }
            .font(.system(size: 10))
            .monospacedDigit()
            .foregroundStyle(palette.secondaryText)
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entries.isEmpty ? "마신 시각 없음" : "마신 시각: \(entries.map { "\(clock($0.date)) \(ml(Int($0.ml.rounded())))" }.joined(separator: ", "))")
        .accessibilityAddTraits(.isStaticText)
    }
}

private func clock(_ date: Date) -> String {
    date.formatted(Days.style.hour().minute())
}

struct EntryList: View {
    let entries: [Store.Entry]
    let newEntry: Date?
    /// 메뉴 막대에서는 세 줄만 보이므로 제목에 몇 번인지 적는다.
    var isSmall = false
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(isSmall ? "오늘 기록" : "마신 물"); Spacer(); Text(isSmall ? "\(entries.count)번" : "측정시간") }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
                .padding(.horizontal, 6)
                .frame(height: 26)
                .accessibilityHidden(true)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated().reversed()), id: \.offset) { _, entry in
                        EntryRow(entry: entry, isNew: entry.date == newEntry, height: isSmall ? 29 : 31)
                    }
                }
            }
            .accessibilityLabel("마신 물 기록")
        }
        .padding(EdgeInsets(top: isSmall ? 0 : 4, leading: isSmall ? 6 : 10, bottom: 0, trailing: isSmall ? 6 : 10))
        .clipShape(.rect(cornerRadius: 10))
    }
}

private struct EntryRow: View {
    let entry: Store.Entry
    let isNew: Bool
    let height: CGFloat
    @Environment(\.palette) private var palette

    var body: some View {
        HStack {
            Text(ml(Int(entry.ml.rounded()))).fontWeight(.semibold)
            Spacer()
            Text(clock(entry.date))
        }
        .font(.system(size: 13))
        .monospacedDigit()
        .foregroundStyle(palette.text)
        .padding(.horizontal, 6)
        .frame(height: height)
        .overlay(alignment: .top) { Rectangle().fill(palette.line).frame(height: 1) }
        .modifier(Arrive(isOn: isNew, y: -14, animation: .easeOut(duration: 0.42).delay(0.12)))
        .accessibilityElement(children: .combine)
    }
}

/// 컵 키. 목록 전체가 Tab 한 자리이고, 화살표로 고르고 Enter로 정보를 연다.
private struct CupKeys: View {
    let store: Store
    let focus: FocusState<Spot?>.Binding
    let showsRing: Bool
    let add: () -> Void
    let edit: (Cup) -> Void
    let remove: (Cup) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if !store.cups.isEmpty {
                        let rows = stride(from: 0, to: store.cups.count, by: 2).map { Array(store.cups.enumerated().dropFirst($0).prefix(2)) }
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(rows, id: \.first!.element.id) { row in
                                HStack(spacing: 8) {
                                    ForEach(row, id: \.element.id) { index, cup in key(cup, index) }
                                    if row.count == 1 { addKey }
                                }
                            }
                        }
                        .focusable()
                        .focusEffectDisabled()
                        .focused(focus, equals: .cups)
                        .onKeyPress(.leftArrow) { move(-1, scroll) }
                        .onKeyPress(.rightArrow) { move(1, scroll) }
                        .onKeyPress(.return) { store.cup.map(edit); return .handled }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("컵")
                    }
                    if store.cups.count.isMultiple(of: 2) { addKey }
                }
                .padding(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(-4) // 테두리와 그림자가 잘리지 않을 만큼 넓힌다
            .scrollIndicators(.never)
            .onAppear { scroll.scrollTo(store.cup?.id) }
        }
    }

    private func move(_ step: Int, _ scroll: ScrollViewProxy) -> KeyPress.Result {
        guard let now = store.cups.firstIndex(where: { $0.id == store.cup?.id }), store.cups.indices.contains(now + step) else { return .handled }
        store.select(store.cups[now + step])
        scroll.scrollTo(store.cups[now + step].id)
        return .handled
    }

    private func key(_ cup: Cup, _ index: Int) -> some View {
        let isSelected = cup.id == store.cup?.id
        return Button { store.select(cup) } label: {
            VStack(alignment: .leading) {
                HStack(alignment: .top) {
                    Badge(color: cup.color, icon: cup.icon)
                    Spacer()
                    if index < 9 {
                        Text("\(index + 1)").font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(palette.secondaryText)
                    }
                }
                Spacer()
                HStack {
                    Text(cup.name).font(.system(size: 12, weight: isSelected ? .semibold : .regular)).foregroundStyle(palette.text).lineLimit(1)
                    Spacer(minLength: 2)
                    Lamp(isOn: isSelected)
                }
            }
            .padding(10)
            .frame(width: 104, height: 92)
        }
        .buttonStyle(CupKeyStyle(isSelected: isSelected))
        .focusable(false)
        .modifier(FocusRing(isOn: isSelected && showsRing && focus.wrappedValue == .cups, radius: 10))
        .simultaneousGesture(TapGesture(count: 2).onEnded { edit(cup) })
        .contextMenu {
            Button("컵 정보 보기") { store.select(cup); edit(cup) }
            Button("컵 삭제", role: .destructive) { remove(cup) }
        }
        .id(cup.id)
        .accessibilityLabel(cup.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "컵 정보 보기") { edit(cup) }
        .accessibilityAction(named: "컵 삭제") { remove(cup) }
    }

    private var addKey: some View {
        Button(action: add) {
            VStack(alignment: .leading) {
                Image(systemName: "plus").font(.system(size: 20, weight: .light)).frame(width: 24, height: 24)
                Spacer()
                Text("컵 추가").font(.system(size: 12))
            }
            .foregroundStyle(palette.secondaryText)
            .padding(10)
            .frame(width: 104, height: 92, alignment: .leading)
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.black.opacity(0.17), lineWidth: 1.5) }
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(BareButton())
        .tabStop(radius: 10, add)
        .focused(focus, equals: .add)
        .accessibilityLabel("컵 추가")
    }
}

private struct CupKeyStyle: ButtonStyle {
    let isSelected: Bool
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? palette.white : palette.panel)
                    .strokeBorder(.black.opacity(0.06))
                    .shadow(color: .black.opacity(0.14), radius: 0, y: configuration.isPressed ? 1 : 3)
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .animation(.linear(duration: 0.08), value: configuration.isPressed)
    }
}
