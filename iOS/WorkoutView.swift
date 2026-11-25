import SwiftUI

struct WorkoutView: View {
    @Environment(Store.self) private var store
    @Binding var dayId: String
    @State private var summary: SummaryData?
    @State private var stats: StatsTarget?
    @State private var confirmFinish = false
    @State private var confirmReset = false
    var onFinished: () -> Void = {}

    var body: some View {
        let day = store.day(dayId)
        let p = store.progress(dayId)
        let started = store.started(dayId)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Format.date(Date(), "EEEEdMMMM").capitalizedFirst).font(.subheadline).foregroundStyle(Theme.muted)
                Text("Тренировка").font(.system(size: 30, weight: .heavy)).padding(.top, 2).padding(.bottom, 14)

                Segmented(items: store.data.program.days.map { ($0.id, $0.name) }, selection: dayId) { dayId = $0 }

                ProgressView(value: Double(p.done), total: Double(max(p.total, 1)))
                    .tint(Theme.accent).padding(.top, 12)
                HStack(spacing: 4) {
                    Text("\(p.done) из \(p.total) подходов")
                    if let started {
                        Text("· идёт")
                        Text(Date(timeIntervalSince1970: Double(started) / 1000), style: .timer).foregroundStyle(Theme.text)
                    }
                }
                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.muted).padding(.top, 6)

                if started == nil && p.done == 0 {
                    PrimaryButton(title: "Начать тренировку") { store.start(dayId); PhoneWatch.launch() }.padding(.top, 14)
                    Text("Запустит секундомер, таймеры на Dynamic Island и тренировку на часах.")
                        .font(.footnote).foregroundStyle(Theme.muted).padding(.top, 8)
                }

                ForEach(Array(day.exercises.enumerated()), id: \.element.id) { idx, ex in
                    ExerciseCard(dayId: dayId, ex: ex, index: idx + 1) { stats = StatsTarget(dayId: dayId, exId: ex.id, metric: .result) }
                        .padding(.top, 12)
                }

                if started != nil || p.done > 0 {
                    NoteField(text: store.data.draft[dayId]?.note ?? "") { store.setNote(dayId, $0) }.padding(.top, 16)
                }
                PrimaryButton(title: "Завершить тренировку") {
                    if p.done == 0 { return }
                    if p.done < p.total { confirmFinish = true } else { finish() }
                }
                .opacity(p.done == 0 ? 0.4 : 1)
                .padding(.top, 20)
                .alert("Выполнено \(p.done) из \(p.total) подходов. Завершить тренировку?", isPresented: $confirmFinish) {
                    Button("Завершить") { finish() }
                    Button("Отмена", role: .cancel) {}
                }
                if started != nil || p.done > 0 {
                    SecondaryButton(title: "Сбросить тренировку") { confirmReset = true }
                        .padding(.top, 10)
                        .alert("Сбросить отметки и секундомер этой тренировки?", isPresented: $confirmReset) {
                            Button("Сбросить", role: .destructive) { store.resetDraft(dayId) }
                            Button("Отмена", role: .cancel) {}
                        }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bg)
        .overlay(alignment: .bottom) { RestPill(dayId: dayId).padding(.bottom, 10) }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .sheet(item: $summary) { SummaryView(data: $0) }
        .sheet(item: $stats) { StatsView(target: $0) }
    }

    private func finish() {
        let draft = store.data.draft[dayId]
        guard let (s, cmp) = store.finish(dayId) else { return }
        // без часов тренировку в «Здоровье» записывает iPhone
        if draft?.hk != true, let start = draft?.startedAt {
            PhoneHealth.saveWorkout(start: Date(timeIntervalSince1970: Double(start) / 1000), end: Date())
        }
        Task { await PhoneHealth.fillBodyWeight(store) }
        summary = SummaryData(session: s, comparisons: cmp)
        onFinished()
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

struct NoteField: View {
    let text: String
    let onChange: (String) -> Void
    @State private var value = ""
    var body: some View {
        TextField("Заметка к тренировке (необязательно)", text: $value, axis: .vertical)
            .lineLimit(2...5)
            .padding(12)
            .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
            .onAppear { value = text }
            .onChange(of: value) { _, v in if v != text { onChange(v) } }
    }
}

/// Плашка отдыха внизу экрана.
struct RestPill: View {
    @Environment(Store.self) private var store
    let dayId: String
    var body: some View {
        if let end = store.restEnd(dayId) {
            HStack(spacing: 14) {
                Text("Отдых").font(.footnote).foregroundStyle(Theme.muted)
                Text(timerInterval: Date.now...end, countsDown: true)
                    .font(.system(size: 22, weight: .heavy).monospacedDigit()).foregroundStyle(Theme.accent)
                    .frame(minWidth: 60)
                Button("+30 с") { store.addRest(dayId) }.buttonStyle(PillButton())
                Button("Пропустить") { store.skipRest(dayId) }.buttonStyle(PillButton())
            }
            .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 8)
            .background(Theme.surface2, in: Capsule())
            .overlay(Capsule().stroke(Theme.line))
            .shadow(color: .black.opacity(0.5), radius: 15, y: 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct PillButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold)).lineLimit(1)
            .padding(.horizontal, 14).frame(minHeight: 40)
            .background(Theme.surface, in: Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct ExerciseCard: View {
    @Environment(Store.self) private var store
    let dayId: String
    let ex: Exercise
    let index: Int
    let onStats: () -> Void

    var body: some View {
        let e = store.entry(dayId, ex)
        let complete = !e.sets.isEmpty && e.sets.allSatisfy(\.done)
        let last = store.data.lastEntry(ex.id, .some(e.equipment))
        let tip = store.data.suggestion(ex, e)
        let durs = store.data.exDurations(dayId)
        Card(highlighted: complete) {
            HStack(alignment: .top, spacing: 12) {
                Text("\(index)").font(.system(size: 14, weight: .bold))
                    .frame(width: 30, height: 30)
                    .foregroundStyle(complete ? Color.black : Theme.muted)
                    .background(complete ? Theme.accent : Theme.surface2, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 8) {
                    Text(ex.name).font(.system(size: 18, weight: .bold))
                    let chips = HStack(spacing: 6) {
                        Chip(text: "\(ex.sets)×\(ex.reps)")
                        if ex.options == nil { Chip(text: Format.kindLabel(ex.kind), ghost: true) }
                        if complete, let d = durs[ex.id], d > 0 { Chip(text: Format.dur(d), ghost: true) }
                    }
                    if let label = store.data.supersetLabel(dayId, ex) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) { chips; Chip(text: label, ghost: true) }
                            VStack(alignment: .leading, spacing: 6) { chips; Chip(text: label, ghost: true) }
                        }
                    } else {
                        chips
                    }
                }
                Spacer(minLength: 0)
                Button(action: onStats) {
                    Image(systemName: "chart.xyaxis.line").font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36).foregroundStyle(Theme.muted)
                        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Прогресс: \(ex.name)")
            }
            if !ex.note.isEmpty { Text(ex.note).font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 10) }
            if let opts = ex.options {
                Segmented(items: opts.map { ($0, Format.eqLabel(ex.kind, $0)) }, selection: e.equipment, small: true) {
                    store.setEquipment(dayId, ex.id, $0)
                }
                .padding(.top, 12)
            }
            if let last {
                (Text("В прошлый раз, \(Format.shortDate(last.date)): ") + Text(Format.sets(ex.kind, last.entry.sets)).foregroundStyle(Theme.text).bold()
                 + Text(last.entry.feel.map { " · \($0.label.lowercased())" } ?? ""))
                    .font(.footnote.monospacedDigit()).foregroundStyle(Theme.muted).padding(.top, 10)
            }
            if let tip {
                Button { if let w = tip.weight { store.applyWeight(dayId, ex.id, w) } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(tip.down ? "↓" : "↑") \(tip.text)").font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tip.down ? Theme.text : Theme.accent)
                        Text(tip.sub).font(.caption).foregroundStyle(Theme.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(tip.down ? Theme.surface2 : Theme.accentDim, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(tip.down ? Theme.line : Theme.accent.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                }
                .buttonStyle(.plain)
                .disabled(tip.weight == nil)
                .padding(.top, 10)
            }
            VStack(spacing: 8) {
                ForEach(Array(e.sets.enumerated()), id: \.offset) { i, s in
                    SetRow(dayId: dayId, ex: ex, entry: e, index: i, set: s)
                }
            }
            .padding(.top, 12)
            HStack(spacing: 16) {
                Button("+ подход") { store.addSet(dayId, ex.id) }
                if e.sets.count > 1 { Button("− убрать") { store.removeSet(dayId, ex.id) } }
            }
            .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.muted).buttonStyle(.plain)
            .padding(.top, 10)
            if complete {
                HStack(spacing: 10) {
                    Text("Как пошло?").font(.footnote).foregroundStyle(Theme.muted)
                    Segmented(items: Feel.allCases.map { ($0, $0.label) }, selection: e.feel, small: true) { store.setFeel(dayId, ex.id, $0) }
                }
                .padding(.top, 12)
            }
        }
    }
}

struct SetRow: View {
    @Environment(Store.self) private var store
    let dayId: String
    let ex: Exercise
    let entry: DraftEntry
    let index: Int
    let set: DraftSet

    var body: some View {
        let target = store.data.targetReps(ex, entry, index)
        HStack(spacing: 8) {
            Text("\(index + 1)").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.muted).frame(width: 22)
            if ex.kind != .body {
                NumField(value: set.w, placeholder: "0", unit: Format.unit(ex.kind, entry.equipment), done: set.done) {
                    store.setWeight(dayId, ex.id, index, $0)
                }
                Text("×").foregroundStyle(Theme.muted)
            }
            NumField(value: set.r.map(Double.init), placeholder: target.map(String.init) ?? "", unit: "повт", decimal: false, done: set.done) {
                store.setReps(dayId, ex.id, index, $0.map { Int($0) })
            }
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                store.toggle(dayId, ex.id, index)
            } label: {
                Image(systemName: "checkmark").font(.system(size: 20, weight: .heavy))
                    .frame(width: 48, height: 48)
                    .foregroundStyle(set.done ? Color.black : Color(white: 0.3))
                    .background(set.done ? Theme.accent : Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Подход \(index + 1) выполнен")
        }
    }
}
