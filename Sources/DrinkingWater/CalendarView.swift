import SwiftUI

extension Days {
    /// 앱의 언어로 쓴 날짜. 한국어는 "2026년 12월", 영어는 "December 2026"처럼 순서도 다르다.
    static var style: Date.FormatStyle { Date.FormatStyle(locale: locale, calendar: calendar) }

    /// 그 달의 날짜를 일요일부터 일곱 칸씩. 달 밖의 칸은 nil.
    static func weeks(of month: Date) -> [[Date?]] {
        let start = Days.month(month), count = calendar.range(of: .day, in: .month, for: start)!.count
        var cells: [Date?] = Array(repeating: nil, count: calendar.component(.weekday, from: start) - 1)
        cells += (0..<count).map { adding($0, .day, to: start) }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    static func number(_ unit: Calendar.Component, _ day: Date) -> Int { calendar.component(unit, from: day) }
    static func isSame(_ a: Date, _ b: Date) -> Bool { calendar.isDate(a, inSameDayAs: b) }
}

struct MiniCalendar: View {
    let session: Session
    let open: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        let day = session.day, year = Days.number(.year, day)
        let title = day.formatted(year == Days.number(.year, session.today) ? Days.style.month(.wide) : Days.style.year().month(.wide))
        Button(action: open) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 12, weight: .bold)).padding(.leading, 5)
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { Text(Days.calendar.veryShortStandaloneWeekdaySymbols[$0]).foregroundStyle(palette.secondaryText).frame(maxWidth: .infinity) }
                    }
                    .frame(maxHeight: .infinity)
                    ForEach(Array(Days.weeks(of: day).enumerated()), id: \.offset) { _, week in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { column in
                                cell(week[column], isWeekend: column % 6 == 0).frame(maxWidth: .infinity)
                            }
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                .font(.system(size: 11))
                .monospacedDigit()
            }
            .foregroundStyle(palette.text)
            .padding(EdgeInsets(top: 12, leading: 10, bottom: 8, trailing: 10))
            .modifier(Panel(isHovered: hovering && isEnabled))
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(BareButton())
        .onHover { hovering = $0 }
        .tabStop(radius: 10, open)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(title) 달력 크게 보기")
        .accessibilityAction { if isEnabled { open() } }
    }

    @ViewBuilder
    private func cell(_ day: Date?, isWeekend: Bool) -> some View {
        if let day {
            let isSelected = Days.isSame(day, session.day), isToday = Days.isSame(day, session.today)
            Text("\(Days.number(.day, day))")
                .fontWeight(isSelected || isToday ? .semibold : .regular)
                .foregroundStyle(isSelected ? palette.buttonText : isWeekend && !isToday ? palette.secondaryText : palette.text)
                .frame(width: 20, height: 18)
                .background {
                    if isSelected { RoundedRectangle(cornerRadius: 5).fill(palette.text) }
                    else if isToday { RoundedRectangle(cornerRadius: 5).strokeBorder(palette.text, lineWidth: 1.5) }
                }
        } else {
            Color.clear.frame(height: 18)
        }
    }
}

struct CalendarView: View {
    let session: Session
    /// 키보드로 열었으면 고른 날에 테두리를 보여 준다.
    @State var showsRing: Bool
    @State private var month: Date
    @State private var cursor: Date
    /// 월을 고르는 중이면 그 해의 1월
    @State private var year: Date?
    @State private var direction = 0.0
    @FocusState private var isGridFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(session: Session, showsRing: Bool) {
        self.session = session
        _showsRing = State(initialValue: showsRing)
        _month = State(initialValue: Days.month(session.day))
        _cursor = State(initialValue: session.day)
    }

    private var yearTitle: String { (year ?? month).formatted(Days.style.year()) }
    private var monthTitle: String { month.formatted(Days.style.year().month(.wide)) }
    private var range: ClosedRange<Date> { session.store.months(until: session.today) }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let year { months(of: year) } else { grid }
        }
        .padding(EdgeInsets(top: 18, leading: 20, bottom: 20, trailing: 20))
        .background(palette.dialog)
        .foregroundStyle(palette.text)
        .onAppear { isGridFocused = true }
        // 위쪽 버튼을 누른 뒤에도 화살표로 날짜를 옮길 수 있게 팝업 전체에서 받는다.
        .onKeyPress(.leftArrow) { move(-1) }
        .onKeyPress(.rightArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-7) }
        .onKeyPress(.downArrow) { move(7) }
        .onExitCommand(perform: escape)
    }

    private func escape() {
        if year == nil { dismiss() } else { showMonths(false) }
    }

    private func showMonths(_ on: Bool) {
        year = on ? Days.calendar.dateInterval(of: .year, for: month)!.start : nil
        if !on { isGridFocused = true }
    }

    // MARK: 위쪽 줄

    private var header: some View {
        HStack(spacing: 4) {
            Button { showMonths(year == nil) } label: {
                HStack(spacing: 6) {
                    Text(year == nil ? monthTitle : yearTitle)
                        .font(.system(size: 17, weight: .bold)).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(palette.secondaryText)
                        .rotationEffect(.degrees(year == nil ? 0 : 180))
                }
                .padding(.horizontal, 8)
                .frame(height: 30)
                .contentShape(.rect(cornerRadius: 8))
            }
            .buttonStyle(BareButton())
            .tabStop { showMonths(year == nil) }
            .padding(.leading, -8)
            .accessibilityHint(year == nil ? "월 고르기" : "달력으로 돌아가기")
            Spacer()
            stepButton("chevron.left", -1)
            Button(action: goToday) { Text("오늘").font(.system(size: 13)).padding(.horizontal, 12).modifier(HeaderButton()) }
                .buttonStyle(BareButton())
                .tabStop(radius: 14, goToday)
            stepButton("chevron.right", 1)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).frame(width: 32, height: 32)
                    .background(palette.gray, in: .circle).contentShape(.circle)
            }
            .buttonStyle(BareButton())
            .tabStop(radius: 16) { dismiss() }
            .padding(.leading, 12)
            .padding(.trailing, -4)
            .accessibilityLabel("닫기")
        }
        .frame(height: 30)
    }

    /// 오늘을 고르되 달력은 닫지 않는다.
    private func goToday() {
        session.show(session.today)
        show(Days.month(session.today))
        year = nil
    }

    private func stepButton(_ symbol: String, _ step: Int) -> some View {
        let target = Days.adding(step, year == nil ? .month : .year, to: year ?? month)
        let isOpen = year == nil ? range.contains(target)
            : Days.number(.year, target) >= Days.number(.year, range.lowerBound) && Days.number(.year, target) <= Days.number(.year, range.upperBound)
        let go = { if year == nil { show(target) } else { year = target } }
        return Button(action: go) {
            Image(systemName: symbol).font(.system(size: 12, weight: .bold)).frame(width: 32).opacity(isOpen ? 1 : 0.3).modifier(HeaderButton())
        }
        .buttonStyle(BareButton())
        .tabStop(radius: 14, go)
        .disabled(!isOpen)
        .accessibilityLabel(year == nil ? (step < 0 ? "지난달" : "다음 달") : (step < 0 ? "지난해" : "다음 해"))
    }

    private func show(_ target: Date, cursor day: Date? = nil) {
        direction = target > month ? 1 : -1
        // 화살표가 시작할 날: 보고 있던 날, 없으면 오늘, 없으면 1일
        cursor = day ?? [session.day, session.today].first { Days.month($0) == target } ?? target
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { month = target }
    }

    // MARK: 날짜

    private var grid: some View {
        let weeks = Days.weeks(of: month)
        return VStack(spacing: 0) {
            HStack(spacing: 1) {
                ForEach(0..<7, id: \.self) {
                    Text(Days.calendar.shortStandaloneWeekdaySymbols[$0]).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.secondaryText)
                        .padding(.trailing, 8).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(EdgeInsets(top: 10, leading: 0, bottom: 6, trailing: 0))
            .accessibilityHidden(true)
            VStack(spacing: 1) {
                ForEach(weeks.indices, id: \.self) { row(weeks[$0], isTight: weeks.count > 5) }
            }
            .padding(1)
            .background(palette.line)
            .id(month)
            .transition(.asymmetric(insertion: .offset(x: direction * 28).combined(with: .opacity), removal: .identity))
            .focusable()
            .focusEffectDisabled()
            .focused($isGridFocused)
            .onKeyPress(.return) { pick(cursor); return .handled }
            .onKeyPress(.space) { pick(cursor); return .handled }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(monthTitle)
        }
    }

    private func row(_ week: [Date?], isTight: Bool) -> some View {
        HStack(spacing: 1) {
            ForEach(0..<7, id: \.self) { column in
                if let day = week[column] {
                    cell(day, isTight: isTight)
                } else {
                    Rectangle().fill(palette.dialog).accessibilityHidden(true)
                }
            }
        }
    }

    /// 화살표로 날짜를 옮기면 달도 따라 넘어간다.
    private func move(_ step: Int) -> KeyPress.Result {
        guard year == nil else { return .ignored }
        let day = Days.adding(step, .day, to: cursor)
        showsRing = true
        if day >= range.lowerBound, day <= session.today {
            if Days.month(day) == month { cursor = day } else { show(Days.month(day), cursor: day) }
            isGridFocused = true
        }
        return .handled
    }

    private func pick(_ day: Date) {
        guard day <= session.today else { return }
        session.show(day)
        dismiss()
    }

    private func cell(_ day: Date, isTight: Bool) -> some View {
        let isSelected = Days.isSame(day, session.day), isToday = Days.isSame(day, session.today), isFuture = day > session.today
        let total = session.store.total(on: day), share = session.store.share(on: day)
        return Button { pick(day) } label: {
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(Days.number(.day, day))")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? palette.buttonText : isFuture ? palette.secondaryText : palette.text)
                    .frame(minWidth: 22, minHeight: 20)
                    .background {
                        if isSelected { RoundedRectangle(cornerRadius: 6).fill(palette.text) }
                        else if isToday { RoundedRectangle(cornerRadius: 6).strokeBorder(palette.text, lineWidth: 1.5) }
                    }
                if !isFuture {
                    Text(total > 0 ? ml(total) : " ")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, isTight ? 0 : 4)
                    ShareDots(share: share).frame(height: 5).padding(.top, isTight ? 3 : 6)
                }
                Spacer(minLength: 0)
            }
            .monospacedDigit()
            .padding(.vertical, isTight ? 2 : 5)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .buttonStyle(DayStyle())
        .focusable(false)
        .disabled(isFuture)
        .overlay {
            if showsRing, isGridFocused, Days.isSame(day, cursor) { Rectangle().strokeBorder(palette.button.opacity(0.55), lineWidth: 3) }
        }
        .accessibilityLabel(day.formatted(Days.style.month(.wide).day().weekday(.wide)) + (isToday ? ", " + String(localized: "오늘") : ""))
        .accessibilityValue(isFuture ? String(localized: "아직 오지 않은 날") : total > 0 ? ml(total) : String(localized: "기록 없음"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: 월 고르기

    private func months(of year: Date) -> some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(0..<3, id: \.self) { row in
                GridRow { ForEach(0..<4, id: \.self) { column in monthButton(Days.adding(row * 4 + column, .month, to: year)) } }
            }
        }
        .padding(.top, 14)
    }

    private func monthButton(_ target: Date) -> some View {
        let isSelected = target == month, isNow = target == range.upperBound, isOpen = range.contains(target)
        let go = {
            show(target)
            showMonths(false)
        }
        return Button(action: go) {
            Text(target.formatted(Days.style.month(.wide)))
                .font(.system(size: 17, weight: isOpen ? .semibold : .regular))
                .foregroundStyle(isSelected ? palette.buttonText : isOpen ? palette.text : palette.secondaryText)
                .padding(.vertical, 5)
                .padding(.horizontal, 14)
                .background {
                    if isSelected { Capsule().fill(palette.text) } else if isNow { Capsule().strokeBorder(palette.text, lineWidth: 1.5) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(palette.line) }
                .opacity(isOpen ? 1 : 0.45)
                .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(BareButton())
        .tabStop(radius: 12, go)
        .disabled(!isOpen)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct HeaderButton: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.frame(minWidth: 32).frame(height: 28).background(palette.gray, in: .capsule).contentShape(.capsule)
    }
}

private struct DayStyle: ButtonStyle {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(hovering && isEnabled ? palette.hover : palette.dialog)
            .contentShape(.rect)
            .onHover { hovering = $0 }
    }
}

/// 그날 목표를 얼마나 채웠는지 보여 주는 점 줄
private struct ShareDots: View {
    let share: Double
    @Environment(\.palette) private var palette

    var body: some View {
        Canvas { context, size in
            var dots = Path()
            for x in stride(from: 3.5, to: size.width - 1, by: 7) { dots.addEllipse(in: CGRect(x: x - 2.1, y: size.height / 2 - 2.1, width: 4.2, height: 4.2)) }
            context.fill(dots, with: .style(Tone(0xc9cdd1)))
            context.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * min(1, share), height: size.height)))
            context.fill(dots, with: .style(palette.water))
        }
    }
}
