import SwiftUI

struct HistoryView: View {
    @Environment(Store.self) private var store
    @State private var month = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: .now))!
    @State private var picked: String?
    @State private var tab = 0
    @State private var timeDay: String?
    @State private var editing: Session?
    @State private var deleting: Session?
    @State private var stats: StatsTarget?
    @State private var bodyWeight: Double?

    var body: some View {
        let sessions = store.data.sessions
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ScreenTitle(text: "История")
                    if sessions.isEmpty {
                        VStack(spacing: 8) {
                            Text("🏋️").font(.system(size: 44))
                            Text("Здесь появятся завершённые тренировки").foregroundStyle(Theme.muted)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        HStack(spacing: 8) {
                            Tile(title: "Всего тренировок", value: "\(sessions.count)")
                            if let bodyWeight { Tile(title: "Вес тела", value: Format.num(bodyWeight), unit: "кг") }
                        }
                        Card { calendar(proxy) }.padding(.top, 12)
                        Segmented(items: [(0, "Тренировки"), (1, "Время")], selection: tab) { tab = $0 }.padding(.top, 16)
                        if tab == 0 { log.id("list") } else { timeView }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 20)
            }
            .tracksBarCollapse()
        }
        .background(ThemedBackground())
        .task { bodyWeight = await PhoneHealth.bodyWeight().map { ($0 * 10).rounded() / 10 } }
        .sheet(item: $editing) { SessionEditView(session: $0) }
        .sheet(item: $stats) { StatsView(target: $0) }
        .confirmationDialog("Удалить эту тренировку из истории?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { if let s = deleting { store.deleteSession(s.id) } }
        }
    }

    // MARK: календарь

    private func calendar(_ proxy: ScrollViewProxy) -> some View {
        let cal = Calendar(identifier: .gregorian)
        let trained = Set(store.data.sessions.map { Format.dayKey($0.dateValue) })
        let days = cal.range(of: .day, in: .month, for: month)!.count
        let lead = (cal.component(.weekday, from: month) + 5) % 7
        let now = Date()
        let isCurrent = cal.isDate(month, equalTo: now, toGranularity: .month)
        let oldest = store.data.sessions.last?.dateValue ?? now
        let hasPrev = month > cal.date(from: cal.dateComponents([.year, .month], from: oldest))!
        let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
        return VStack(spacing: 10) {
            HStack {
                Button { month = cal.date(byAdding: .month, value: -1, to: month)! } label: { Image(systemName: "chevron.left") }
                    .disabled(!hasPrev)
                Spacer()
                Text(Format.date(month, "LLLLy").capitalizedFirst).font(.headline)
                Spacer()
                Button { month = cal.date(byAdding: .month, value: 1, to: month)! } label: { Image(systemName: "chevron.right") }
                    .disabled(isCurrent)
            }
            .buttonStyle(.plain).foregroundStyle(Theme.muted)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { Text($0).font(.caption2).foregroundStyle(Theme.muted) }
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 1) }
                ForEach(1...days, id: \.self) { n in
                    let date = cal.date(byAdding: .day, value: n - 1, to: month)!
                    let key = Format.dayKey(date)
                    let on = trained.contains(key)
                    let today = cal.isDateInToday(date)
                    let cell = Text("\(n)")
                        .font(.system(size: 13, weight: on ? .heavy : .medium).monospacedDigit())
                        .lineLimit(1).fixedSize()
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .foregroundStyle(on ? Color.black : Theme.muted)
                        .background(on ? Theme.accent : Theme.surface2, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(today ? Theme.muted : .clear, lineWidth: 1.5))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(picked == key ? Theme.accent : .clear, lineWidth: 2).padding(-3))
                        .opacity(date > now ? 0.35 : 1)
                    if on {
                        Button {
                            picked = picked == key ? nil : key
                            tab = 0
                            withAnimation { proxy.scrollTo("list", anchor: .top) }
                        } label: { cell }
                        .buttonStyle(.plain)
                    } else { cell }
                }
            }
        }
    }

    // MARK: список

    private var log: some View {
        let all = store.data.sessions
        let pickedList = picked.map { k in all.filter { Format.dayKey($0.dateValue) == k } } ?? []
        let list = pickedList.isEmpty ? Array(all.prefix(2)) : pickedList
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(text: pickedList.isEmpty ? "Последние тренировки" : Format.date(pickedList[0].dateValue, "dMMMM"))
                if !pickedList.isEmpty {
                    Button("Последние тренировки") { picked = nil }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.muted).fixedSize()
                        .padding(.top, 14)
                }
            }
            .padding(.bottom, -8)
            ForEach(list) { s in sessionCard(s) }
            if pickedList.isEmpty && all.count > 2 {
                Text("Остальные тренировки — нажмите на отмеченную дату в календаре.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }

    private func sessionCard(_ s: Session) -> some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.dayName).font(.headline)
                    Text(Format.longDate(s.date)).font(.footnote).foregroundStyle(Theme.muted)
                    Text("\(s.entries.count) упр. · \(s.entries.reduce(0) { $0 + $1.sets.count }) подх.\(s.duration.map { " · " + Format.minutes(Double($0)) } ?? "")\(s.bodyWeight.map { " · вес \(Format.num($0)) кг" } ?? "")")
                        .font(.footnote).foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("Изменить") { editing = s }.foregroundStyle(Theme.muted)
                Button("Удалить") { deleting = s }.foregroundStyle(Theme.danger).padding(.leading, 10)
            }
            .font(.subheadline.weight(.semibold)).buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(s.entries.enumerated()), id: \.offset) { _, e in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 1) {
                            (Text(e.name).fontWeight(.semibold)
                             + Text(e.equipment.map { " · " + Format.eqLabel(e.kind, $0).lowercased() } ?? "").foregroundStyle(Theme.muted)
                             + Text(e.feel.map { " · " + $0.label.lowercased() } ?? "").foregroundStyle(Theme.muted))
                            Text(Format.sets(e.kind, e.sets)).foregroundStyle(Theme.accent).monospacedDigit()
                        }
                        Spacer()
                        if let d = e.duration { Text(Format.dur(Double(d))).foregroundStyle(Theme.muted).monospacedDigit() }
                    }
                    .font(.subheadline)
                }
            }
            .padding(.top, 12)
            if !s.note.isEmpty {
                Divider().overlay(Theme.line).padding(.top, 12)
                Text(s.note).font(.subheadline).italic().foregroundStyle(Theme.muted).padding(.top, 10)
            }
        }
    }

    // MARK: время по упражнениям

    private var timeView: some View {
        let dayId = timeDay ?? store.data.nearestDayId()
        let day = store.day(dayId)
        let sess = store.data.sessions.filter { $0.dayId == day.id }
        let totals = sess.compactMap(\.duration).filter { $0 > 0 }.prefix(5)
        let rows = day.exercises.map { ex -> (Exercise, Double, Int, Int) in
            let ds = sess.compactMap { s in s.entries.first { $0.exId == ex.id }?.duration }.filter { $0 > 0 }.prefix(5)
            return (ex, ds.isEmpty ? 0 : Double(ds.reduce(0, +)) / Double(ds.count), ds.first ?? 0, ds.count)
        }
        let maxAvg = max(rows.map(\.1).max() ?? 1, 1)
        let sum = rows.map(\.1).reduce(0, +)
        return VStack(alignment: .leading, spacing: 12) {
            Segmented(items: store.data.program.days.map { ($0.id, $0.name) }, selection: day.id, small: true) { timeDay = $0 }
                .padding(.top, 12)
            if sum == 0 {
                Text("Данных пока нет. Нажмите «Начать тренировку» перед первым подходом — после завершения здесь появится время по каждому упражнению.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
            } else {
                Card {
                    (Text(totals.isEmpty ? "" : "Вся тренировка в среднем: ") + Text(totals.isEmpty ? "" : Format.minutes(Double(totals.reduce(0, +)) / Double(totals.count))).foregroundStyle(Theme.text).bold()
                     + Text(totals.isEmpty ? "По последним 5 тренировкам, вместе с отдыхом" : " · по последним 5 тренировкам, вместе с отдыхом"))
                        .font(.footnote).foregroundStyle(Theme.muted).padding(.bottom, 4)
                    ForEach(rows, id: \.0.id) { ex, avg, last, n in
                        Button { stats = StatsTarget(dayId: day.id, exId: ex.id, metric: .time) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(ex.name).fontWeight(.semibold)
                                    Spacer()
                                    Text(n > 0 ? Format.dur(avg) : "—").fontWeight(.heavy).monospacedDigit()
                                }
                                if n > 0 {
                                    GeometryReader { g in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Theme.surface2)
                                            Capsule().fill(Theme.accent).frame(width: g.size.width * avg / maxAvg)
                                        }
                                    }
                                    .frame(height: 6)
                                    Text("\(Int((avg / sum * 100).rounded()))% тренировки · в последний раз \(Format.dur(Double(last)))")
                                        .font(.caption.monospacedDigit()).foregroundStyle(Theme.muted)
                                } else {
                                    Text("нет данных").font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Theme.line)
                    }
                }
                Text("Нажмите на упражнение, чтобы увидеть, как менялось время от тренировки к тренировке.").font(.footnote).foregroundStyle(Theme.muted)
            }
        }
    }
}

struct SessionEditView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var session: Session

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Format.longDate(session.date)).font(.subheadline).foregroundStyle(Theme.muted)
                    ForEach(session.entries.indices, id: \.self) { ei in entryCard(ei) }
                    SectionTitle(text: "Заметка")
                    NoteField(text: session.note) { session.note = $0 }
                }
                .padding(.horizontal, 16).padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ThemedBackground())
            .navigationTitle(session.dayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить", action: save).fontWeight(.bold) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Готово") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                }
            }
        }
        .presentationBackground(Theme.bg)
    }

    private func entryCard(_ ei: Int) -> some View {
        let e = session.entries[ei]
        return Card {
            HStack(alignment: .firstTextBaseline) {
                Text(e.name).font(.system(size: 18, weight: .bold))
                Spacer()
                if let eq = e.equipment { Chip(text: Format.eqLabel(e.kind, eq), ghost: true) }
            }
            VStack(spacing: 8) {
                ForEach(e.sets.indices, id: \.self) { si in setRow(ei, si) }
            }
            .padding(.top, 12)
            Button("+ подход") {
                session.entries[ei].sets.append(LoggedSet(w: session.entries[ei].sets.last?.w ?? .empty, r: .empty))
            }
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.muted).buttonStyle(.plain)
            .padding(.top, 10)
            HStack(spacing: 10) {
                Text("Как пошло?").font(.footnote).foregroundStyle(Theme.muted)
                Segmented(items: Feel.allCases.map { ($0, $0.label) }, selection: e.feel, small: true) { f in
                    session.entries[ei].feel = session.entries[ei].feel == f ? nil : f
                }
            }
            .padding(.top, 12)
        }
    }

    private func setRow(_ ei: Int, _ si: Int) -> some View {
        let e = session.entries[ei]
        let set = e.sets[si]
        return HStack(spacing: 8) {
            Text("\(si + 1)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.muted).frame(width: 22)
            if e.kind != .body {
                NumField(value: set.w.value, placeholder: "0", unit: Format.unit(e.kind, e.equipment)) { session.entries[ei].sets[si].w = Num($0) }
                Text("×").foregroundStyle(Theme.muted)
            }
            NumField(value: set.r.value, placeholder: "0", unit: "повт", decimal: false) { session.entries[ei].sets[si].r = Num($0) }
            Button {
                session.entries[ei].sets.remove(at: si)
            } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold))
                    .frame(width: 48, height: 48).foregroundStyle(Theme.muted)
                    .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить подход \(si + 1)")
        }
        .id("\(ei)-\(si)-\(e.sets.count)")
    }

    private func save() {
        var s = session
        s.entries = s.entries.map { e in var e = e; e.sets = e.sets.filter { $0.r.value != nil }; return e }.filter { !$0.sets.isEmpty }
        guard !s.entries.isEmpty else { return }
        s.note = s.note.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateSession(s)
        dismiss()
    }
}
