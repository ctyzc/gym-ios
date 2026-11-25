import SwiftUI
import WatchKit

enum WTheme {
    static let accent = Color(red: 198 / 255, green: 244 / 255, blue: 50 / 255)
    static let muted = Color(red: 139 / 255, green: 146 / 255, blue: 161 / 255)
    static let surface = Color(red: 29 / 255, green: 32 / 255, blue: 39 / 255)
}

struct HomeView: View {
    @Environment(Store.self) private var store
    var body: some View {
        let next = store.data.nearestDayId()
        let active = store.data.program.days.first { store.started($0.id) != nil }
        List {
            if let active {
                Button { WatchNav.shared.start(active.id) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Продолжить").font(.caption2).foregroundStyle(.black.opacity(0.7))
                        Text(active.name).font(.headline).foregroundStyle(.black)
                    }
                }
                .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(WTheme.accent))
            }
            ForEach(store.data.program.days) { day in
                if day.id != active?.id {
                    Button { WatchNav.shared.start(day.id) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(day.id == next && active == nil ? "Следующая" : "Начать").font(.caption2).foregroundStyle(WTheme.muted)
                            Text(day.name).font(.headline)
                            Text("\(day.exercises.count) упражнений").font(.caption2).foregroundStyle(WTheme.muted)
                        }
                    }
                }
            }
            if let last = store.data.sessions.first {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Последняя").font(.caption2).foregroundStyle(WTheme.muted)
                    Text("\(last.dayName) · \(Format.shortDate(last.date))").font(.footnote)
                }
                .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Gym")
    }
}

/// Обратный отсчёт отдыха поверх экрана.
struct RestBanner: View {
    @Environment(Store.self) private var store
    let dayId: String
    var body: some View {
        if let end = store.restEnd(dayId) {
            HStack(spacing: 6) {
                Text(timerInterval: Date.now...end, countsDown: true)
                    .font(.system(.title3, design: .rounded).monospacedDigit().weight(.heavy))
                    .foregroundStyle(WTheme.accent)
                Spacer(minLength: 0)
                Button { store.addRest(dayId) } label: { Text("+30").font(.footnote.weight(.semibold)) }
                    .buttonStyle(.bordered).frame(width: 46)
                Button { store.skipRest(dayId) } label: { Image(systemName: "forward.end.fill").font(.footnote) }
                    .buttonStyle(.bordered).frame(width: 40)
            }
        }
    }
}

struct WatchWorkoutView: View {
    @Environment(Store.self) private var store
    let dayId: String
    @State private var confirm = false
    @State private var confirmReset = false
    @State private var nothingDone = false

    var body: some View {
        let day = store.day(dayId)
        let p = store.progress(dayId)
        List {
            Section {
                HStack {
                    if let s = store.started(dayId) {
                        Text(Date(timeIntervalSince1970: Double(s) / 1000), style: .timer)
                            .font(.system(.title3, design: .rounded).monospacedDigit().weight(.semibold))
                    }
                    Spacer()
                    Text("\(p.done)/\(p.total)").font(.footnote.monospacedDigit()).foregroundStyle(WTheme.muted)
                    if let hr = WorkoutManager.shared.heartRate {
                        Label("\(Int(hr))", systemImage: "heart.fill").font(.footnote.monospacedDigit()).foregroundStyle(.red).labelStyle(.titleAndIcon)
                    }
                }
                .listRowBackground(Color.clear)
                RestBanner(dayId: dayId).listRowBackground(Color.clear)
                if let (ex, _) = store.nextUp(dayId) {
                    NavigationLink(value: Route.exercise(dayId, ex.id)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Дальше").font(.caption2).foregroundStyle(.black.opacity(0.7))
                            Text(ex.name).font(.headline).foregroundStyle(.black).lineLimit(2)
                        }
                    }
                    .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(WTheme.accent))
                }
            }
            Section {
                ForEach(day.exercises) { ex in
                    let e = store.entry(dayId, ex)
                    let done = e.sets.filter(\.done).count
                    NavigationLink(value: Route.exercise(dayId, ex.id)) {
                        HStack {
                            Text(ex.name).font(.footnote).lineLimit(2)
                            Spacer()
                            Text("\(done)/\(e.sets.count)").font(.footnote.monospacedDigit())
                                .foregroundStyle(done == e.sets.count ? WTheme.accent : WTheme.muted)
                        }
                    }
                }
            }
            Section {
                Button("Завершить") {
                    if p.done == 0 { nothingDone = true } else if p.done < p.total { confirm = true } else { finish() }
                }
                .foregroundStyle(WTheme.accent)
                Button("Сбросить тренировку", role: .destructive) { confirmReset = true }
            }
        }
        .navigationTitle(day.name)
        .alert("Сделано \(p.done) из \(p.total). Завершить?", isPresented: $confirm) {
            Button("Завершить") { finish() }
            Button("Продолжить", role: .cancel) {}
        }
        .alert("Отметьте хотя бы один подход — пустую тренировку не сохранить", isPresented: $nothingDone) {
            Button("Сбросить тренировку", role: .destructive) {
                store.resetDraft(dayId)
                WorkoutManager.shared.end(save: false)
                WatchNav.shared.path = []
            }
            Button("OK", role: .cancel) {}
        }
        .alert("Сбросить отметки и секундомер? Тренировка не сохранится.", isPresented: $confirmReset) {
            Button("Сбросить", role: .destructive) {
                store.resetDraft(dayId)
                WorkoutManager.shared.end(save: false)
                WatchNav.shared.path = []
            }
            Button("Отмена", role: .cancel) {}
        }
    }

    private func finish() {
        guard let (s, cmp) = store.finish(dayId) else { nothingDone = true; return }
        Link.shared.sendSession(s)
        WorkoutManager.shared.end(save: true)
        WatchNav.shared.path = []
        WatchNav.shared.summary = SummaryInfo(session: s, comparisons: cmp)
    }
}

struct WatchExerciseView: View {
    @Environment(Store.self) private var store
    let dayId: String
    let exId: String
    @State private var selected: Int?
    @State private var weight: Double = 0
    @State private var reps: Int = 0
    @State private var loadedFor: Int?

    var body: some View {
        let day = store.day(dayId)
        if let ex = day.exercises.first(where: { $0.id == exId }) { content(ex) }
    }

    private func content(_ ex: Exercise) -> some View {
        let e = store.entry(dayId, ex)
        let current = selected ?? e.sets.firstIndex { !$0.done } ?? max(0, e.sets.count - 1)
        let set = e.sets.indices.contains(current) ? e.sets[current] : DraftSet()
        let target = store.data.targetReps(ex, e, current)
        let complete = e.sets.allSatisfy(\.done)
        let step = ex.kind == .machine ? 2.5 : (e.equipment.flatMap { Logic.step[$0] } ?? 2.5)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                RestBanner(dayId: dayId)
                Text(ex.name).font(.headline).lineLimit(2)
                Text("Подход \(current + 1) из \(e.sets.count)" + (target.map { " · цель \($0)" } ?? ""))
                    .font(.caption2).foregroundStyle(WTheme.muted)

                if let opts = ex.options {
                    HStack(spacing: 4) {
                        ForEach(opts, id: \.self) { o in
                            Button(Format.eqLabel(ex.kind, o)) { store.setEquipment(dayId, ex.id, o); loadedFor = nil }
                                .font(.caption2.weight(.semibold))
                                .buttonStyle(.bordered)
                                .tint(e.equipment == o ? WTheme.accent : .gray)
                        }
                    }
                }
                if let tip = store.data.suggestion(ex, e), let w = tip.weight {
                    Button { store.applyWeight(dayId, ex.id, w); loadedFor = nil } label: {
                        Text("\(tip.down ? "↓" : "↑") \(tip.text)").font(.caption2.weight(.semibold)).multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.bordered).tint(tip.down ? .gray : WTheme.accent)
                }

                HStack(spacing: 6) {
                    if ex.kind != .body {
                        VStack(spacing: 0) {
                            Text(Format.num(weight)).font(.system(size: 30, weight: .heavy, design: .rounded).monospacedDigit())
                            Text(Format.unit(ex.kind, e.equipment)).font(.caption2).foregroundStyle(WTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(WTheme.surface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(WTheme.accent.opacity(0.6)))
                        .focusable()
                        .digitalCrownRotation($weight, from: 0, through: 400, by: step, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
                    }
                    VStack(spacing: 2) {
                        Text("\(reps)").font(.system(size: 30, weight: .heavy, design: .rounded).monospacedDigit())
                        HStack(spacing: 4) {
                            Button { reps = max(0, reps - 1) } label: { Image(systemName: "minus") }
                            Button { reps += 1 } label: { Image(systemName: "plus") }
                        }
                        .buttonStyle(.bordered).controlSize(.mini)
                    }
                    .frame(maxWidth: .infinity)
                }
                if ex.kind != .body { Text("Вес — колёсиком Digital Crown").font(.system(size: 10)).foregroundStyle(WTheme.muted) }

                Button {
                    commit(ex, current)
                    let marking = !set.done
                    store.toggle(dayId, ex.id, current)
                    WKInterfaceDevice.current().play(set.done ? .click : .success)
                    selected = nil
                    loadedFor = nil
                    // суперсет: сразу к следующему упражнению круга
                    if marking, let g = ex.superset, let next = store.nextUp(dayId), next.ex.superset == g, next.ex.id != ex.id,
                       !WatchNav.shared.path.isEmpty {
                        WatchNav.shared.path[WatchNav.shared.path.count - 1] = .exercise(dayId, next.ex.id)
                    }
                } label: {
                    Label(set.done ? "Снять отметку" : "Готово", systemImage: set.done ? "arrow.uturn.backward" : "checkmark")
                        .font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(set.done ? .gray : WTheme.accent)
                .foregroundStyle(set.done ? .white : .black)

                HStack(spacing: 4) {
                    ForEach(e.sets.indices, id: \.self) { i in
                        Button { commit(ex, current); selected = i; loadedFor = nil } label: {
                            Text("\(i + 1)").font(.caption.weight(.bold)).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(e.sets[i].done ? WTheme.accent : (i == current ? .white : .gray))
                    }
                }

                if complete {
                    Text("Как пошло?").font(.caption2).foregroundStyle(WTheme.muted)
                    HStack(spacing: 4) {
                        ForEach(Feel.allCases, id: \.self) { f in
                            Button(f.label) { store.setFeel(dayId, ex.id, f) }
                                .font(.system(size: 11, weight: .semibold)).buttonStyle(.bordered)
                                .tint(e.feel == f ? WTheme.accent : .gray)
                        }
                    }
                }
                if complete || ex.superset != nil, let next = store.nextUp(dayId), next.ex.id != ex.id {
                    NavigationLink(value: Route.exercise(dayId, next.ex.id)) {
                        Text("Дальше: \(next.ex.name)").font(.footnote.weight(.semibold)).lineLimit(2)
                    }
                }
            }
        }
        .navigationTitle("\(store.progress(dayId).done)/\(store.progress(dayId).total)")
        .onAppear { load(ex, e, current, target) }
        .onChange(of: current) { _, c in load(ex, store.entry(dayId, ex), c, store.data.targetReps(ex, store.entry(dayId, ex), c)) }
        .onChange(of: e.sets[safe: current]?.w) { _, _ in if loadedFor == nil { load(ex, store.entry(dayId, ex), current, target) } }
        .onDisappear { commit(ex, current) }
    }

    private func load(_ ex: Exercise, _ e: DraftEntry, _ i: Int, _ target: Int?) {
        guard e.sets.indices.contains(i) else { return }
        weight = e.sets[i].w ?? 0
        reps = e.sets[i].r ?? target ?? 0
        loadedFor = i
    }

    /// Записывает вес и повторы с часов в общий черновик — только если изменились.
    private func commit(_ ex: Exercise, _ i: Int) {
        let e = store.entry(dayId, ex)
        guard loadedFor == i, e.sets.indices.contains(i) else { return }
        if ex.kind != .body, (e.sets[i].w ?? 0) != weight { store.setWeight(dayId, ex.id, i, weight > 0 ? weight : nil) }
        if e.sets[i].r != reps { store.setReps(dayId, ex.id, i, reps) }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct WatchSummaryView: View {
    let info: SummaryInfo
    var body: some View {
        let s = info.session
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                Text("Готово 💪").font(.title3.weight(.heavy))
                Text("\(s.duration.map { Format.dur(Double($0)) } ?? "—") · \(s.entries.reduce(0) { $0 + $1.sets.count }) подх.")
                    .font(.footnote.monospacedDigit()).foregroundStyle(WTheme.muted)
                ForEach(Array(s.entries.enumerated()), id: \.offset) { i, e in
                    let c = info.comparisons[i]
                    VStack(alignment: .leading, spacing: 1) {
                        Text(e.name).font(.footnote.weight(.semibold)).lineLimit(1)
                        HStack {
                            Text(c.text).font(.caption2.monospacedDigit())
                                .foregroundStyle(c.dir == .up ? WTheme.accent : WTheme.muted)
                            if c.record { Text("рекорд").font(.caption2.weight(.heavy)).foregroundStyle(.black).padding(.horizontal, 5).background(WTheme.accent, in: Capsule()) }
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }
}
