import Foundation
import Observation

enum Change: Equatable {
    case draft(String)   // текущая тренировка дня
    case sessions
    case program
    case settings
}

/// Состояние приложения и все действия. Общий для iPhone и часов.
@MainActor
@Observable
final class Store {
    var data: AppData
    /// Вызывается после каждого локального изменения — платформа синхронизирует его дальше.
    @ObservationIgnored var onChange: ((Change) -> Void)?

    @ObservationIgnored private let url: URL

    init(fileName: String = "gym.json") {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent(fileName)
        if let raw = try? Data(contentsOf: url), var d = try? JSON.decoder.decode(AppData.self, from: raw) {
            d.migrate()
            data = d
        } else {
            data = AppData()
        }
        upgradeProgram()
    }

    /// Встроенная программа обновилась — заменяет старую. История сохраняется, на сайт и часы уходит при синхронизации.
    private func upgradeProgram() {
        guard (data.programVersion ?? 0) < Logic.programVersion else { return }
        data.program = Logic.defaultProgram()
        data.programUpdatedAt = nowMs()
        data.draft = [:]
        data.programVersion = Logic.programVersion
        save()
    }

    func save() {
        guard let raw = try? JSON.encoder.encode(data) else { return }
        try? raw.write(to: url, options: .atomic)
        WidgetShare.publish(data)
    }

    private func changed(_ c: Change) {
        save()
        onChange?(c)
    }

    // MARK: чтение

    var restDefault: Int { data.settings.rest ?? 90 }
    var soundOn: Bool { data.settings.sound != false }
    func day(_ id: String) -> Day { data.day(id) }
    func entry(_ dayId: String, _ ex: Exercise) -> DraftEntry { data.peekEntry(dayId, ex) }
    func progress(_ dayId: String) -> (done: Int, total: Int) { data.dayProgress(dayId) }
    func started(_ dayId: String) -> Millis? { data.draftStart(dayId) }
    func restEnd(_ dayId: String) -> Date? {
        guard let e = data.draft[dayId]?.restEnd, e > nowMs() else { return nil }
        return Date(timeIntervalSince1970: Double(e) / 1000)
    }
    func restSeconds(for ex: Exercise) -> Int { restDefault == 0 ? 0 : (ex.rest ?? restDefault) }

    /// Упражнение и номер подхода, который делать следующим.
    /// В суперсете — по кругу: упражнение группы, где сделано меньше всего подходов.
    func nextUp(_ dayId: String) -> (ex: Exercise, set: Int)? {
        let all = day(dayId).exercises
        for ex in all {
            guard entry(dayId, ex).sets.contains(where: { !$0.done }) else { continue }
            let group = ex.superset.map { g in all.filter { $0.superset == g } } ?? [ex]
            var best: (ex: Exercise, set: Int, done: Int)?
            for m in group {
                let e = entry(dayId, m)
                guard let i = e.sets.firstIndex(where: { !$0.done }) else { continue }
                let done = e.sets.filter(\.done).count
                if best == nil || done < best!.done { best = (m, i, done) }
            }
            return best.map { ($0.ex, $0.set) }
        }
        return nil
    }

    /// Следующее упражнение того же круга суперсета — тогда отдыхать не нужно.
    private func continuesRound(_ dayId: String, after ex: Exercise) -> Bool {
        guard let g = ex.superset, let next = nextUp(dayId), next.ex.superset == g else { return false }
        let all = day(dayId).exercises
        guard let a = all.firstIndex(where: { $0.id == ex.id }), let b = all.firstIndex(where: { $0.id == next.ex.id }) else { return false }
        return b > a
    }

    // MARK: черновик

    private func mutateEntry(_ dayId: String, _ exId: String, _ body: (inout DraftEntry, Exercise) -> Void) {
        guard let ex = day(dayId).exercises.first(where: { $0.id == exId }) else { return }
        var e = data.entryFor(dayId, ex)
        body(&e, ex)
        e.mod = nowMs()
        data.draft[dayId]!.entries[exId] = e
        changed(.draft(dayId))
    }

    private func mutateDraft(_ dayId: String, _ body: (inout Draft) -> Void) {
        var d = data.draft[dayId] ?? Draft()
        body(&d)
        d.mod = nowMs()
        data.draft[dayId] = d
        changed(.draft(dayId))
    }

    func start(_ dayId: String) {
        _ = data.dayProgress(dayId)
        data.finishedAt[dayId] = nil
        mutateDraft(dayId) { $0.startedAt = nowMs() }
    }

    /// Отмечает подход. Возвращает секунды отдыха, если его нужно запустить.
    @discardableResult
    func toggle(_ dayId: String, _ exId: String, _ i: Int) -> Int {
        var restFor = 0
        let now = nowMs()
        if data.draftStart(dayId) == nil { data.draft[dayId, default: Draft()].startedAt = now; data.draft[dayId]!.mod = now }
        data.finishedAt[dayId] = nil
        mutateEntry(dayId, exId) { e, ex in
            guard e.sets.indices.contains(i) else { return }
            if e.sets[i].done {
                e.sets[i].done = false
                e.sets[i].t = nil
            } else {
                if e.sets[i].r == nil { e.sets[i].r = data.targetReps(ex, e, i) }
                e.sets[i].done = true
                e.sets[i].t = now
                restFor = restSeconds(for: ex)
            }
        }
        if restFor > 0, let ex = day(dayId).exercises.first(where: { $0.id == exId }), continuesRound(dayId, after: ex) {
            skipRest(dayId)
            return 0
        }
        let p = progress(dayId)
        if restFor > 0, p.done < p.total { startRest(dayId, restFor) } else if restFor > 0 { skipRest(dayId) }
        return p.done < p.total ? restFor : 0
    }

    func setWeight(_ dayId: String, _ exId: String, _ i: Int, _ w: Double?) {
        mutateEntry(dayId, exId) { e, _ in if e.sets.indices.contains(i) { e.sets[i].w = w } }
    }
    func setReps(_ dayId: String, _ exId: String, _ i: Int, _ r: Int?) {
        mutateEntry(dayId, exId) { e, _ in if e.sets.indices.contains(i) { e.sets[i].r = r } }
    }
    func setEquipment(_ dayId: String, _ exId: String, _ eq: Equipment) {
        mutateEntry(dayId, exId) { e, ex in
            e.equipment = eq
            data.fillSets(ex, &e)
        }
    }
    func applyWeight(_ dayId: String, _ exId: String, _ w: Double) {
        mutateEntry(dayId, exId) { e, _ in for i in e.sets.indices where !e.sets[i].done { e.sets[i].w = w } }
    }
    func addSet(_ dayId: String, _ exId: String) {
        mutateEntry(dayId, exId) { e, _ in e.sets.append(DraftSet(w: e.sets.last?.w, r: nil)) }
    }
    func removeSet(_ dayId: String, _ exId: String) {
        mutateEntry(dayId, exId) { e, _ in if e.sets.count > 1 { e.sets.removeLast() } }
    }
    func setFeel(_ dayId: String, _ exId: String, _ f: Feel) {
        mutateEntry(dayId, exId) { e, _ in e.feel = e.feel == f ? nil : f }
    }
    func setNote(_ dayId: String, _ note: String) { mutateDraft(dayId) { $0.note = note } }
    /// Часы начали записывать тренировку в «Здоровье».
    func markWatchHealth(_ dayId: String) {
        guard data.draft[dayId]?.hk != true else { return }
        mutateDraft(dayId) { $0.hk = true }
    }

    func startRest(_ dayId: String, _ seconds: Int) {
        mutateDraft(dayId) { $0.restEnd = nowMs() + Millis(seconds) * 1000; $0.restTotal = seconds }
    }
    func addRest(_ dayId: String, _ seconds: Int = 30) {
        mutateDraft(dayId) { d in
            let base = max(d.restEnd ?? 0, nowMs())
            d.restEnd = base + Millis(seconds) * 1000
            d.restTotal = (d.restTotal ?? 0) + seconds
        }
    }
    func skipRest(_ dayId: String) {
        guard data.draft[dayId]?.restEnd != nil else { return }
        mutateDraft(dayId) { $0.restEnd = nil; $0.restTotal = nil }
    }

    func resetDraft(_ dayId: String) {
        data.draft[dayId] = nil
        data.finishedAt[dayId] = nowMs()
        changed(.draft(dayId))
    }

    /// Завершает тренировку дня. nil — если ни одного подхода не отмечено.
    func finish(_ dayId: String) -> (Session, [Comparison])? {
        guard let (session, cmp) = data.buildSession(dayId) else { return nil }
        data.sessions.insert(session, at: 0)
        data.draft[dayId] = nil
        data.finishedAt[dayId] = nowMs()
        changed(.draft(dayId))
        changed(.sessions)
        return (session, cmp)
    }

    // MARK: история

    func updateSession(_ s: Session) {
        guard let i = data.sessions.firstIndex(where: { $0.id == s.id }) else { return }
        var s = s
        s.updatedAt = nowMs()
        data.sessions[i] = s
        data.pruneDrafts()
        changed(.sessions)
    }
    func deleteSession(_ id: String) {
        data.sessions.removeAll { $0.id == id }
        data.deleted[id] = nowMs()
        data.pruneDrafts()
        changed(.sessions)
    }

    // MARK: программа

    private func touchProgram() {
        data.programUpdatedAt = nowMs()
        changed(.program)
    }
    func saveExercise(_ dayId: String, _ ex: Exercise) {
        guard let di = data.program.days.firstIndex(where: { $0.id == dayId }) else { return }
        if let i = data.program.days[di].exercises.firstIndex(where: { $0.id == ex.id }) {
            data.program.days[di].exercises[i] = ex
            data.draft[dayId]?.entries[ex.id] = nil
        } else {
            data.program.days[di].exercises.append(ex)
        }
        touchProgram()
    }
    func deleteExercise(_ dayId: String, _ exId: String) {
        guard let di = data.program.days.firstIndex(where: { $0.id == dayId }) else { return }
        data.program.days[di].exercises.removeAll { $0.id == exId }
        data.draft[dayId]?.entries[exId] = nil
        touchProgram()
    }
    func moveExercise(_ dayId: String, from: IndexSet, to: Int) {
        guard let di = data.program.days.firstIndex(where: { $0.id == dayId }) else { return }
        var list = data.program.days[di].exercises
        let moving = from.map { list[$0] }
        for i in from.sorted(by: >) { list.remove(at: i) }
        let dest = to - from.filter { $0 < to }.count
        list.insert(contentsOf: moving, at: dest)
        data.program.days[di].exercises = list
        touchProgram()
    }
    func resetProgram() {
        data.program = Logic.defaultProgram()
        data.draft = [:]
        touchProgram()
    }

    // MARK: настройки

    func setRestDefault(_ s: Int) { data.settings.rest = s; data.settingsUpdatedAt = nowMs(); changed(.settings) }
    func setSound(_ on: Bool) { data.settings.sound = on; data.settingsUpdatedAt = nowMs(); changed(.settings) }

    // MARK: приём с других устройств

    /// Применяет данные извне без повторной отправки туда же.
    func applyRemote(_ body: (inout AppData) -> Bool) -> Bool {
        let changed = body(&data)
        if changed { save() }
        return changed
    }
}
