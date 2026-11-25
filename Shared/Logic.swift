import Foundation

/// Логика тренировок — перенос функций из index.html один в один.
enum Logic {
    static let options: [Kind: [Equipment]] = [.free: [.barbell, .dumbbell], .plate: [.plate, .dumbbell]]
    static let step: [Equipment: Double] = [.barbell: 2.5, .dumbbell: 1, .plate: 2.5]
    static let staleMs: Millis = 6 * 3600 * 1000

    static let dayRename: [String: (String, String)] = ["wed": ("Среда", "День А"), "sun": ("Воскресенье", "День Б")]

    /// Версия встроенной программы. Если на устройстве программа старее — она заменяется (история сохраняется).
    static let programVersion = 2

    /// Фулбади 3 раза в неделю (A/B/C, Пн/Ср/Пт, ~60 минут): 2 базовых упражнения + суперсеты.
    /// Прогрессия двойная: все подходы на верх диапазона — прибавляй вес.
    static func defaultProgram() -> Program {
        func ex(_ id: String, _ name: String, sets: Int = 3, _ reps: String, _ kind: Kind, _ equipment: Equipment? = nil,
                weight: Num = .empty, rest: Int, superset: String? = nil, note: String = "") -> Exercise {
            Exercise(id: id, name: name, sets: sets, reps: reps, kind: kind, equipment: equipment, weight: weight,
                     note: note, rest: rest, superset: superset)
        }
        let base = "1–2 повтора в запасе."
        let iso = "0–1 повтор в запасе."
        return Program(days: [
            Day(id: "a", name: "A · Пн", exercises: [
                ex("bench", "Жим штанги лёжа", "6-8", .free, .barbell, weight: 45, rest: 180,
                   note: "\(base) Разминка: гриф ×10 → 30 кг ×5 → 37,5 кг ×3."),
                ex("squat", "Гоблет-присед", "8-12", .free, .dumbbell, weight: 18, rest: 120,
                   note: "\(base) Гантель у груди. Через 4–6 недель переключи на «Штанга» — присед со штангой с пустого грифа 20 кг, в раме с ограничителями."),
                ex("lat-pulldown", "Тяга верхнего блока к груди", "8-12", .machine, weight: 40, rest: 90, superset: "A1",
                   note: "Суперсет с жимом гантелей сидя. \(base)"),
                ex("ohp", "Жим гантелей сидя", "8-12", .free, .dumbbell, weight: 10, rest: 90, superset: "A1",
                   note: "\(base) Через 4–6 недель можно перейти на жим штанги стоя (переключи на «Штанга», начни с 20 кг)."),
                ex("curl", "Сгибания со штангой / EZ", "8-12", .free, .barbell, weight: 17.5, rest: 75, superset: "A2",
                   note: "Суперсет с разгибаниями на блоке. \(iso)"),
                ex("triceps", "Разгибания рук на блоке", "10-15", .machine, rest: 75, superset: "A2",
                   note: "Вес на 12 повторов с 1 в запасе."),
                ex("lateral-raise", "Махи гантелями в стороны", "12-20", .free, .dumbbell, weight: 5, rest: 60, superset: "A3",
                   note: "Суперсет с подъёмом коленей. \(iso)"),
                ex("knee-raise", "Подъём коленей в висе", "8-15", .body, rest: 60, superset: "A3"),
            ]),
            Day(id: "b", name: "B · Ср", exercises: [
                ex("rdl", "Румынская тяга", "8-10", .free, .barbell, weight: 35, rest: 150,
                   note: "\(base) Спина прямая, таз назад, гриф скользит по ногам."),
                ex("row", "Тяга штанги в наклоне", "8-12", .free, .barbell, weight: 25, rest: 120,
                   note: "\(base) Если поясница устаёт после румынской — тяга с упором грудью."),
                ex("incline-press", "Жим гантелей на наклонной (30°)", "8-12", .free, .dumbbell, weight: 15, rest: 90, superset: "B1",
                   note: "Суперсет со сгибаниями ног. \(base)"),
                ex("leg-curl", "Сгибания ног лёжа", "10-15", .machine, rest: 90, superset: "B1",
                   note: "Вес на 12 повторов с 1 в запасе."),
                ex("hammer-curl", "Молотковые сгибания", "10-15", .free, .dumbbell, weight: 9, rest: 75, superset: "B2",
                   note: "Суперсет с разгибаниями из-за головы. \(iso)"),
                ex("overhead-triceps", "Разгибания из-за головы на блоке", "10-15", .machine, rest: 75, superset: "B2",
                   note: "Вес на 12 повторов с 1 в запасе."),
                ex("cable-lateral", "Махи в стороны в кроссовере", "12-20", .machine, weight: 5, rest: 60, superset: "B3",
                   note: "Суперсет со скручиваниями. 2,5–5 кг на блоке. \(iso)"),
                ex("cable-crunch", "Скручивания на блоке на коленях", "10-15", .machine, rest: 60, superset: "B3",
                   note: "Вес на 12 повторов с 1 в запасе."),
            ]),
            Day(id: "c", name: "C · Пт", exercises: [
                ex("leg-press", "Жим ногами", "10-15", .machine, weight: 75, rest: 120, note: base),
                ex("pull-up", "Подтягивания", "6-10", .body, rest: 120,
                   note: "Если не выходит 6 — гравитрон или тяга блока обратным хватом."),
                ex("db-bench", "Жим гантелей лёжа", "8-12", .free, .dumbbell, weight: 17, rest: 90, superset: "C1",
                   note: "Суперсет с тягой горизонтального блока. Можно жим в тренажёре. \(base)"),
                ex("cable-row", "Тяга горизонтального блока", "10-12", .machine, rest: 90, superset: "C1",
                   note: "Вес на 12 повторов с 1–2 в запасе."),
                ex("incline-curl", "Сгибания гантелей на наклонной", "10-15", .free, .dumbbell, weight: 7, rest: 75, superset: "C2",
                   note: "Суперсет с брусьями. \(iso)"),
                ex("dips", "Отжимания на брусьях", "8-15", .body, rest: 75, superset: "C2",
                   note: "Или французский жим с EZ-грифом 15–20 кг."),
                ex("lateral-raise", "Махи гантелями в стороны", "12-20", .free, .dumbbell, weight: 5, rest: 60, superset: "C3",
                   note: "Трисет: махи → боковая планка → кисти. \(iso)"),
                ex("side-plank", "Боковая планка", sets: 2, "30-45", .body, rest: 60, superset: "C3",
                   note: "Секунды на каждую сторону."),
                ex("wrist-curl", "Сгибания кистей со штангой", sets: 2, "15-20", .free, .barbell, weight: 15, rest: 60, superset: "C3",
                   note: "Через неделю — разгибания кистей обратным хватом, 10–12 кг."),
            ]),
        ])
    }

    static func repRange(_ reps: String) -> (lo: Int, hi: Int) {
        let nums = reps.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        let lo = nums.first ?? 0
        return (lo, nums.count > 1 ? nums[1] : lo)
    }

    static func uid() -> String {
        String(nowMs(), radix: 36) + String(Int.random(in: 0..<60_466_176), radix: 36)
    }
}

// MARK: - Предложения и сравнения

struct Suggestion: Equatable {
    var text: String
    var sub: String
    var weight: Double?
    var down = false
}

enum Direction: String { case up, down, same, new }

struct Comparison: Equatable {
    var dir: Direction
    var text: String
    var record = false
}

extension AppData {
    mutating func migrate() {
        for di in program.days.indices {
            if let r = Logic.dayRename[program.days[di].id], r.0 == program.days[di].name { program.days[di].name = r.1 }
        }
        for si in sessions.indices {
            if let r = Logic.dayRename[sessions[si].dayId], r.0 == sessions[si].dayName { sessions[si].dayName = r.1 }
        }
    }

    func day(_ id: String) -> Day { program.days.first { $0.id == id } ?? program.days[0] }

    /// «Суперсет» / «Трисет», если упражнение делается в связке с другими.
    func supersetLabel(_ dayId: String, _ ex: Exercise) -> String? {
        guard let g = ex.superset else { return nil }
        let n = day(dayId).exercises.filter { $0.superset == g }.count
        return n >= 3 ? "Трисет" : n == 2 ? "Суперсет" : nil
    }

    func lastEntry(_ exId: String, _ equipment: Equipment??) -> (entry: Entry, date: String)? {
        for s in sessions {
            if let e = s.entries.first(where: { $0.exId == exId && (equipment == nil || $0.equipment == equipment!) }) {
                return (e, s.date)
            }
        }
        return nil
    }

    /// Все записи упражнения с данным снарядом, от старых к новым.
    func exHistory(_ exId: String, _ equipment: Equipment?) -> [(date: String, entry: Entry)] {
        sessions.compactMap { s in
            s.entries.first { $0.exId == exId && $0.equipment == equipment }.map { (s.date, $0) }
        }.reversed()
    }

    func draftStart(_ dayId: String) -> Millis? {
        guard let t = draft[dayId]?.startedAt, nowMs() - t < Logic.staleMs else { return nil }
        return t
    }

    /// Дни чередуются: начатая тренировка, иначе день после последнего сделанного.
    func nearestDayId() -> String {
        let days = program.days
        if let d = days.first(where: { draftStart($0.id) != nil }) { return d.id }
        let i = sessions.first.flatMap { s in days.firstIndex { $0.id == s.dayId } } ?? -1
        return days[(i + 1) % days.count].id
    }

    // MARK: черновик

    func fillSets(_ ex: Exercise, _ entry: inout DraftEntry) {
        let last = lastEntry(ex.id, .some(entry.equipment))?.entry
        let count = max(ex.sets, entry.sets.count, 1)
        for i in 0..<count {
            if i < entry.sets.count, entry.sets[i].done { continue }
            let ls = last.map { $0.sets.indices.contains(i) ? $0.sets[i] : $0.sets.last }.flatMap { $0 }
            let w: Double? = ls != nil ? ls!.w.value : (entry.equipment == ex.equipment ? ex.weight.value : nil)
            let cur = i < entry.sets.count ? entry.sets[i] : nil
            let set = DraftSet(w: w, r: cur?.r, done: false)
            if i < entry.sets.count { entry.sets[i] = set } else { entry.sets.append(set) }
        }
    }

    /// Запись упражнения в черновике; создаётся с подстановкой прошлых весов.
    mutating func entryFor(_ dayId: String, _ ex: Exercise) -> DraftEntry {
        var d = draft[dayId] ?? Draft()
        let opts = ex.options
        if let e = d.entries[ex.id], opts.map({ o in e.equipment.map(o.contains) ?? false }) ?? (e.equipment == nil) {
            return e
        }
        let prev = lastEntry(ex.id, nil)?.entry.equipment
        var e = DraftEntry(equipment: opts.map { o in prev.flatMap { o.contains($0) ? $0 : nil } ?? ex.equipment } ?? nil, sets: [])
        fillSets(ex, &e)
        d.entries[ex.id] = e
        draft[dayId] = d
        return e
    }

    /// То же без изменения состояния (для отображения).
    func peekEntry(_ dayId: String, _ ex: Exercise) -> DraftEntry {
        var copy = self
        return copy.entryFor(dayId, ex)
    }

    func dayProgress(_ dayId: String) -> (done: Int, total: Int) {
        var copy = self
        var done = 0, total = 0
        for ex in day(dayId).exercises {
            for s in copy.entryFor(dayId, ex).sets { total += 1; if s.done { done += 1 } }
        }
        return (done, total)
    }

    /// Цель на подход: тот же вес — на повтор больше; вес вырос — нижняя граница; снижен — верхняя.
    func targetReps(_ ex: Exercise, _ entry: DraftEntry, _ i: Int) -> Int? {
        let (lo, hi) = Logic.repRange(ex.reps)
        guard let last = lastEntry(ex.id, .some(entry.equipment))?.entry, let ls = (last.sets.indices.contains(i) ? last.sets[i] : last.sets.last) else {
            return lo > 0 ? lo : nil
        }
        let prev = Int(ls.r.number)
        if ex.kind != .body, entry.sets.indices.contains(i) {
            let w = entry.sets[i].w ?? 0, lw = ls.w.number
            if w > lw { return lo > 0 ? lo : prev }
            if w < lw { return hi > 0 ? hi : prev }
        }
        if hi == 0 { return prev }
        if prev >= hi { return ex.kind == .body ? prev + 1 : hi }
        return prev + 1
    }

    func suggestion(_ ex: Exercise, _ entry: DraftEntry) -> Suggestion? {
        let hist = exHistory(ex.id, entry.equipment).map(\.entry)
        let (_, hi) = Logic.repRange(ex.reps)
        guard let last = hist.last, hi > 0 else { return nil }
        let u = Format.unit(ex.kind, entry.equipment)
        func topW(_ e: Entry) -> Double { e.sets.map { $0.w.number }.max() ?? 0 }
        func totalReps(_ e: Entry) -> Double { e.sets.reduce(0) { $0 + $1.r.number } }
        let top = topW(last)

        if last.sets.count >= ex.sets, last.sets.allSatisfy({ $0.r.number >= Double(hi) }) {
            let head = "В прошлый раз все подходы по \(hi)"
            if last.feel == .hard { return Suggestion(text: "Закрепи этот вес", sub: "\(head), но было тяжело — повтори ещё раз, прибавишь в следующий") }
            if ex.kind == .body { return Suggestion(text: "Пора усложнять", sub: "\(head) — добавь повторов или возьми отягощение") }
            if top == 0 { return Suggestion(text: "Пора прибавить вес", sub: head) }
            if ex.kind == .machine {
                if entry.sets.allSatisfy({ $0.done || ($0.w ?? 0) > top }) { return nil }
                return Suggestion(text: "Пора прибавить вес", sub: "\(head) × \(Format.num(top)) кг — ставь следующий шаг тренажёра")
            }
            let w = top + (entry.equipment.flatMap { Logic.step[$0] } ?? 2.5)
            if entry.sets.allSatisfy({ $0.done || ($0.w ?? 0) >= w }) { return nil }
            return Suggestion(text: "Пора прибавить: \(Format.num(w)) \(u)", sub: "\(head) × \(Format.num(top)) — нажми, чтобы подставить", weight: w)
        }

        // Застой: 3 тренировки на одном весе без роста повторов → сброс ~10%
        guard ex.kind != .body, top > 0, hist.count >= 3 else { return nil }
        let three = Array(hist.suffix(3))
        guard three.allSatisfy({ topW($0) == top }), totalReps(three[2]) <= totalReps(three[0]) else { return nil }
        let step = ex.kind == .machine ? 5 : (entry.equipment.flatMap { Logic.step[$0] } ?? 2.5)
        var w = (top * 0.9 / step).rounded() * step
        if w >= top { w = top - step }
        guard w > 0 else { return nil }
        if entry.sets.allSatisfy({ $0.done || (($0.w ?? 0) > 0 && ($0.w ?? 0) <= w) }) { return nil }
        return Suggestion(text: "Вес не идёт — сбрось до \(Format.num(w)) \(u)",
                          sub: "3 тренировки на \(Format.num(top)) \(u) без роста повторов. Убери \(Format.num(top - w)) \(u) и набирай заново — нажми, чтобы подставить",
                          weight: w, down: true)
    }

    /// Время упражнения — сумма промежутков от предыдущего отмеченного подхода до каждого его подхода.
    func exDurations(_ dayId: String) -> [String: Double] {
        guard let d = draft[dayId], let start = d.startedAt else { return [:] }
        var ev: [(id: String, t: Millis)] = []
        for ex in day(dayId).exercises {
            for s in d.entries[ex.id]?.sets ?? [] where s.done { if let t = s.t { ev.append((ex.id, t)) } }
        }
        ev.sort { $0.t < $1.t }
        var out: [String: Double] = [:]
        var prev = start
        for x in ev {
            out[x.id, default: 0] += Double(max(0, x.t - prev)) / 1000
            prev = max(prev, x.t)
        }
        return out
    }

    /// Сравнение упражнения с прошлым разом — до сохранения новой тренировки.
    func compare(_ e: Entry) -> Comparison {
        let hist = exHistory(e.exId, e.equipment).map(\.entry)
        guard let prev = hist.last else { return Comparison(dir: .new, text: "первая запись") }
        let byWeight = e.kind != .body && e.sets.contains { $0.w.number > 0 }
        func top(_ x: Entry) -> Double { x.sets.map { $0.w.number }.max() ?? 0 }
        func reps(_ s: ArraySlice<LoggedSet>) -> Double { s.reduce(0) { $0 + $1.r.number } }
        func bestSet(_ x: Entry) -> Double { x.sets.map { $0.r.number }.max() ?? 0 }
        let metric: (Entry) -> Double = byWeight ? top : bestSet
        let record = metric(e) > (hist.map(metric).max() ?? 0)
        if byWeight, top(e) != top(prev) {
            let d = top(e) - top(prev)
            return Comparison(dir: d > 0 ? .up : .down, text: "\(d > 0 ? "↑ +" : "↓ −")\(Format.num(abs(d))) кг", record: record)
        }
        let k = min(e.sets.count, prev.sets.count)
        let d = Int(reps(e.sets.prefix(k)) - reps(prev.sets.prefix(k)))
        if d == 0 { return Comparison(dir: .same, text: "= как в прошлый раз", record: record) }
        return Comparison(dir: d > 0 ? .up : .down, text: "\(d > 0 ? "↑ +" : "↓ −")\(abs(d)) повт.", record: record)
    }

    /// Собирает тренировку из отмеченных подходов. nil — если ничего не отмечено.
    func buildSession(_ dayId: String) -> (Session, [Comparison])? {
        let day = day(dayId)
        guard let d = draft[dayId] else { return nil }
        let durs = exDurations(dayId)
        var entries: [Entry] = []
        var lastT: Millis = 0
        for ex in day.exercises {
            guard let e = d.entries[ex.id] else { continue }
            let doneSets = e.sets.filter(\.done)
            if doneSets.isEmpty { continue }
            for s in doneSets { lastT = max(lastT, s.t ?? 0) }
            let dur = Int((durs[ex.id] ?? 0).rounded())
            entries.append(Entry(exId: ex.id, name: ex.name, kind: ex.kind, equipment: e.equipment,
                                 sets: doneSets.map { LoggedSet(w: Num($0.w), r: Num($0.r.map(Double.init))) },
                                 feel: e.feel, duration: dur > 0 ? dur : nil))
        }
        guard !entries.isEmpty else { return nil }
        let cmp = entries.map(compare)
        let duration: Int? = d.startedAt.flatMap { s in lastT > s ? Int(((Double(lastT - s)) / 1000).rounded()) : nil }
        let session = Session(id: Logic.uid(), date: ISO.string(), dayId: day.id, dayName: day.name, entries: entries,
                              duration: duration, note: d.note.trimmingCharacters(in: .whitespacesAndNewlines), updatedAt: nowMs())
        return (session, cmp)
    }

    /// Черновики без отметок пересобираются, чтобы подхватить исправленную историю.
    mutating func pruneDrafts() {
        for (id, d) in draft where d.startedAt == nil && !d.entries.values.contains(where: { $0.sets.contains(where: \.done) }) {
            draft[id] = nil
        }
    }

    // MARK: синхронизация с Gist (как mergeRemote на сайте)

    /// Возвращает true, если локальные данные изменились.
    @discardableResult
    mutating func merge(remote: SyncPayload) -> Bool {
        let before = try? JSON.encoder.encode(payload)
        let freshDevice = programUpdatedAt == 0 && sessions.isEmpty
        var del = remote.deleted
        for (k, t) in deleted { del[k] = max(del[k] ?? 0, t) }
        var byId: [String: Session] = [:]
        for x in sessions + remote.sessions where del[x.id] == nil {
            if let cur = byId[x.id], (x.updatedAt ?? 0) <= (cur.updatedAt ?? 0) { continue }
            byId[x.id] = x
        }
        sessions = byId.values.sorted { $0.date > $1.date }
        deleted = del
        if !remote.program.days.isEmpty, remote.programUpdatedAt > programUpdatedAt || freshDevice {
            program = remote.program
            programUpdatedAt = remote.programUpdatedAt
        }
        if remote.settingsUpdatedAt > settingsUpdatedAt {
            settings = remote.settings
            settingsUpdatedAt = remote.settingsUpdatedAt
        }
        migrate()
        return (try? JSON.encoder.encode(payload)) != before
    }

    /// Слияние черновика с другого устройства (часы ↔ iPhone): по каждому упражнению побеждает более позднее изменение.
    @discardableResult
    mutating func mergeDraft(_ dayId: String, _ other: Draft) -> Bool {
        if let fin = finishedAt[dayId], max(other.mod, other.entries.values.map(\.mod).max() ?? 0) <= fin { return false }
        var mine = draft[dayId] ?? Draft()
        let before = mine
        for (exId, e) in other.entries where e.mod > (mine.entries[exId]?.mod ?? -1) { mine.entries[exId] = e }
        if other.mod > mine.mod {
            mine.startedAt = other.startedAt ?? mine.startedAt
            mine.note = other.note
            mine.restEnd = other.restEnd
            mine.restTotal = other.restTotal
            mine.mod = other.mod
        } else if mine.startedAt == nil, let s = other.startedAt {
            mine.startedAt = s
        }
        if other.hk == true { mine.hk = true }
        draft[dayId] = mine
        return mine != before
    }

    /// Тренировку дня завершили или сбросили на другом устройстве.
    @discardableResult
    mutating func endDraft(_ dayId: String, at t: Millis) -> Bool {
        var changed = false
        if (finishedAt[dayId] ?? 0) < t { finishedAt[dayId] = t; changed = true }
        if let d = draft[dayId], max(d.mod, d.entries.values.map(\.mod).max() ?? 0) <= t { draft[dayId] = nil; changed = true }
        return changed
    }

    /// Добавляет тренировку, пришедшую с другого устройства.
    @discardableResult
    mutating func insertSession(_ s: Session) -> Bool {
        if deleted[s.id] != nil || sessions.contains(where: { $0.id == s.id }) { return false }
        sessions.append(s)
        sessions.sort { $0.date > $1.date }
        let t = s.updatedAt ?? nowMs()
        finishedAt[s.dayId] = max(finishedAt[s.dayId] ?? 0, t)
        if let d = draft[s.dayId], max(d.mod, d.entries.values.map(\.mod).max() ?? 0) <= t { draft[s.dayId] = nil }
        return true
    }
}
