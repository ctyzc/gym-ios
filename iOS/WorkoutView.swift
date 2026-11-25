import SwiftUI

struct WorkoutView: View {
    @Environment(Store.self) private var store
    @Binding var dayId: String
    @State private var summary: SummaryData?
    @State private var stats: StatsTarget?
    @State private var confirmFinish = false
    @State private var confirmReset = false
    @State private var sheet: SheetTarget?
    var onFinished: () -> Void = {}

    var body: some View {
        let day = store.day(dayId)
        let p = store.progress(dayId)
        let started = store.started(dayId)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle(text: "Тренировка", subtitle: Format.date(Date(), "EEEEdMMMM").capitalizedFirst)

                Segmented(items: store.data.program.days.map { ($0.id, $0.name) }, selection: dayId) { dayId = $0 }

                ProgressLine(fraction: Double(p.done) / Double(max(p.total, 1))).padding(.top, 16)
                HStack(spacing: 4) {
                    Text("\(p.done) из \(p.total) подходов")
                    if let started {
                        Text("· идёт")
                        Text(Date(timeIntervalSince1970: Double(started) / 1000), style: .timer).foregroundStyle(Theme.text)
                    }
                }
                .font(.footnote.monospacedDigit()).foregroundStyle(Theme.muted).padding(.top, 6)

                if started == nil && p.done == 0 {
                    PrimaryButton(title: "Начать тренировку") { store.start(dayId); PhoneWatch.launch() }.padding(.top, 16)
                    Text("Запустит секундомер, таймеры на Dynamic Island и тренировку на часах.")
                        .font(.footnote).foregroundStyle(Theme.muted).padding(.top, 8)
                    WarmupCard { sheet = .warmup }.padding(.top, 16)
                }

                ForEach(Array(day.exercises.enumerated()), id: \.element.id) { idx, ex in
                    ExerciseCard(dayId: dayId, ex: ex, index: idx + 1,
                                 onStats: { stats = StatsTarget(dayId: dayId, exId: ex.id, metric: .result) },
                                 onPhoto: { sheet = .exercise(ex.id) })
                        .padding(.top, 12)
                        .appearStagger(idx)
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
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .tracksBarCollapse()
        .background(ThemedBackground())
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
        .sheet(item: $summary) { SummaryView(data: $0) }
        .sheet(item: $stats) { StatsView(target: $0) }
        .sheet(item: $sheet) { target in
            switch target {
            case .warmup:
                ExerciseSheet(gallery: ExerciseLibrary.warmup, title: "Разминка", prescription: "5–7 минут",
                              note: "3–4 минуты лёгкого кардио, затем 2–3 разминочных подхода в первом упражнении с нарастающим весом.")
            case .exercise(let exId):
                if let ex = day.exercises.first(where: { $0.id == exId }) {
                    let eq = store.entry(dayId, ex).equipment
                    ExerciseSheet(gallery: ExerciseLibrary.gallery(for: ex.id, equipment: eq), title: ex.name,
                                  prescription: "\(ex.sets) × \(ex.reps.replacingOccurrences(of: "-", with: "–"))" + (ex.rest.map { " · отдых \(Format.dur(Double($0)))" } ?? ""),
                                  note: ex.note)
                }
            }
        }
    }

    enum SheetTarget: Identifiable, Hashable {
        case warmup, exercise(String)
        var id: String { switch self { case .warmup: "warmup"; case .exercise(let e): e } }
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

struct ExerciseCard: View {
    @Environment(Store.self) private var store
    let dayId: String
    let ex: Exercise
    let index: Int
    let onStats: () -> Void
    let onPhoto: () -> Void

    var body: some View {
        let e = store.entry(dayId, ex)
        let complete = !e.sets.isEmpty && e.sets.allSatisfy(\.done)
        let last = store.data.lastEntry(ex.id, .some(e.equipment))
        let tip = store.data.suggestion(ex, e)
        let durs = store.data.exDurations(dayId)
        let media = ExerciseLibrary.media(for: ex.id, equipment: e.equipment)
        let group = store.data.supersetLabel(dayId, ex)
        Card(highlighted: complete) {
            HStack(alignment: .center, spacing: 12) {
                Button(action: onPhoto) {
                    ExerciseThumb(media: media, size: 56, radius: 12)
                        .overlay {
                            if complete {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.black.opacity(0.5))
                                Image(systemName: "checkmark").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.text)
                            }
                        }
                        .animation(Motion.quick, value: complete)
                }
                .buttonStyle(PressableStyle(pressScale: 0.92))
                .accessibilityLabel("Техника: \(ex.name)")
                VStack(alignment: .leading, spacing: 3) {
                    Text(title(media, e)).font(.system(size: 17, weight: .semibold)).lineLimit(2)
                    Text(subtitle(group, complete ? durs[ex.id] : nil)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button(action: onStats) { Image(systemName: "chart.xyaxis.line") }
                    .buttonStyle(IconButtonStyle())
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
                Button("+ подход") { Haptics.tap(); store.addSet(dayId, ex.id) }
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

extension ExerciseCard {
    /// «3×8–12 · тренажёр · суперсет · 4:12» — как строка исполнителя у трека.
    func subtitle(_ group: String?, _ dur: Double?) -> String {
        var parts = ["\(ex.sets)×\(ex.reps.replacingOccurrences(of: "-", with: "–"))"]
        if ex.kind == .body { parts.append(Format.kindLabel(ex.kind).lowercased()) }
        if let group { parts.append(group.lowercased()) }
        if let dur, dur > 0 { parts.append(Format.dur(dur)) }
        return parts.joined(separator: " · ")
    }

    /// Снаряд переключили (гоблет → штанга, гантели → штанга стоя) — название берётся у кадра.
    func title(_ media: ExerciseMedia?, _ e: DraftEntry) -> String {
        guard let media, e.equipment != ex.equipment, ExerciseLibrary.media(for: ex.id, equipment: ex.equipment) != media else { return ex.name }
        return media.name
    }
}

/// Разминка перед тренировкой: два кадра, по нажатию — шторка с техникой.
struct WarmupCard: View {
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                HStack(spacing: -18) {
                    ForEach(Array(ExerciseLibrary.warmup.enumerated()), id: \.offset) { i, m in
                        ExerciseThumb(media: m, size: 44, radius: 10)
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.panel, lineWidth: 2))
                            .zIndex(Double(-i))
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Разминка").font(.system(size: 16, weight: .semibold))
                    Text("5–7 мин · кардио и разминочные подходы").font(.subheadline).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
            }
            .padding(12)
            .glassPanel(cornerRadius: Theme.radius, interactive: true)
            .foregroundStyle(Theme.text)
        }
        .buttonStyle(PressableStyle(pressScale: 0.98))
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
                Haptics.thud()
                store.toggle(dayId, ex.id, index)
            } label: {
                Image(systemName: "checkmark").font(.system(size: 18, weight: .bold))
                    .frame(width: 46, height: 46)
                    .foregroundStyle(set.done ? Theme.onAccent : Color.white.opacity(0.35))
                    .background(Circle().fill(set.done ? Theme.accent : Theme.surface2))
                    .animation(Motion.quick, value: set.done)
            }
            .buttonStyle(PressableStyle(pressScale: 0.86))
            .accessibilityLabel("Подход \(index + 1) выполнен")
        }
    }
}
