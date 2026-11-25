import XCTest

final class LogicTests: XCTestCase {
    private func session(_ id: String, daysAgo: Int, day: String = "a", _ entries: [Entry], updatedAt: Millis? = 1) -> Session {
        let d = Date().addingTimeInterval(Double(-daysAgo) * 86400)
        return Session(id: id, date: ISO.string(d), dayId: day, dayName: day,
                       entries: entries, duration: 3000, note: "", updatedAt: updatedAt)
    }
    private func bench(_ w: Double, _ reps: [Double], feel: Feel? = nil, ex: String = "bench", kind: Kind = .free, eq: Equipment? = .barbell) -> Entry {
        Entry(exId: ex, name: ex, kind: kind, equipment: eq, sets: reps.map { LoggedSet(w: Num(w), r: Num($0)) }, feel: feel)
    }
    private func ex(_ data: AppData, _ id: String) -> Exercise {
        data.program.days.flatMap(\.exercises).first { $0.id == id }!
    }

    func testTargetsAfterPreviousResults() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(45, [8, 7, 6])])]
        let b = ex(d, "bench")
        let e = d.entryFor("a", b)
        XCTAssertEqual((0..<3).map { d.targetReps(b, e, $0) }, [8, 8, 7])
        var heavier = e
        heavier.sets[0].w = 47.5
        XCTAssertEqual(d.targetReps(b, heavier, 0), 6, "вес вырос — нижняя граница")
        XCTAssertEqual(e.sets.map(\.w), [45, 45, 45], "веса подставлены с прошлого раза")
    }

    func testBumpSuggestion() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(45, [8, 8, 8])])]
        let b = ex(d, "bench")
        let s = d.suggestion(b, d.entryFor("a", b))
        XCTAssertEqual(s?.weight, 47.5)
        XCTAssertEqual(s?.text, "Пора прибавить: 47.5 кг")
    }

    func testHoldWeightWhenHard() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(45, [8, 8, 8], feel: .hard)])]
        let b = ex(d, "bench")
        XCTAssertEqual(d.suggestion(b, d.entryFor("a", b))?.text, "Закрепи этот вес")
    }

    func testStallDeload() {
        var d = AppData()
        d.sessions = [4, 11, 18].enumerated().map { i, n in session("s\(i)", daysAgo: n, [bench(40, [9, 8, 8], ex: "row")]) }
        let r = ex(d, "row")
        let s = d.suggestion(r, d.entryFor("a", r))
        XCTAssertEqual(s?.weight, 35)
        XCTAssertEqual(s?.down, true)
        XCTAssertEqual(s?.text, "Вес не идёт — сбрось до 35 кг")
    }

    func testCompareFewerSets() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(0, [18, 16, 15], ex: "crunch", kind: .body, eq: nil)])]
        let fewer = Entry(exId: "crunch", name: "c", kind: .body, equipment: nil, sets: [LoggedSet(w: .empty, r: 19)])
        let c = d.compare(fewer)
        XCTAssertEqual(c.dir, .up)
        XCTAssertEqual(c.text, "↑ +1 повт.")
        XCTAssertTrue(c.record)
    }

    func testFinishBuildsSessionWithDurations() {
        var d = AppData()
        let b = ex(d, "bench")
        _ = d.entryFor("a", b)
        let start = nowMs() - 600_000
        d.draft["a"]!.startedAt = start
        for i in 0..<3 { d.draft["a"]!.entries["bench"]!.sets[i].done = true; d.draft["a"]!.entries["bench"]!.sets[i].r = 10; d.draft["a"]!.entries["bench"]!.sets[i].t = start + Millis(i + 1) * 100_000 }
        let (s, cmp) = d.buildSession("a")!
        XCTAssertEqual(s.entries.count, 1)
        XCTAssertEqual(s.entries[0].duration, 300)
        XCTAssertEqual(s.duration, 300)
        XCTAssertEqual(cmp[0].dir, .new)
    }

    func testAlternation() {
        var d = AppData()
        XCTAssertEqual(d.nearestDayId(), "a")
        d.sessions = [session("a", daysAgo: 1, day: "a", [])]
        XCTAssertEqual(d.nearestDayId(), "b")
        d.sessions = [session("c", daysAgo: 1, day: "c", [])]
        XCTAssertEqual(d.nearestDayId(), "a", "после C — снова A")
        d.sessions = [session("old", daysAgo: 1, day: "wed", [])]
        XCTAssertEqual(d.nearestDayId(), "a", "после дня старой программы — A")
        d.draft["b"] = Draft(startedAt: nowMs())
        XCTAssertEqual(d.nearestDayId(), "b", "начатая тренировка важнее")
    }

    func testMergeThreeDevicesWithDeletion() throws {
        var a = AppData()
        a.sessions = [session("old1", daysAgo: 8, [bench(25, [10])])]
        var b = AppData()
        b.sessions = [session("b1", daysAgo: 3, day: "b", [bench(30, [12], ex: "triceps", kind: .machine, eq: nil)])]
        b.merge(remote: a.payload)
        XCTAssertEqual(Set(b.sessions.map(\.id)), ["old1", "b1"])
        b.sessions.removeAll { $0.id == "old1" }
        b.deleted["old1"] = nowMs()
        b.settings.rest = 120
        b.settingsUpdatedAt = nowMs()
        XCTAssertTrue(a.merge(remote: b.payload))
        XCTAssertEqual(a.sessions.map(\.id), ["b1"])
        XCTAssertEqual(a.settings.rest, 120)
        var fresh = AppData()
        a.program.days[0].exercises[1].sets = 4
        a.programUpdatedAt = nowMs()
        fresh.merge(remote: a.payload)
        XCTAssertEqual(fresh.program.days[0].exercises[1].sets, 4)
    }

    func testDraftMergeLastWriterWins() {
        var phone = AppData()
        let b = ex(phone, "bench")
        _ = phone.entryFor("a", b)
        var watch = phone
        watch.draft["a"]!.entries["bench"]!.sets[0].done = true
        watch.draft["a"]!.entries["bench"]!.mod = nowMs() + 10
        XCTAssertTrue(phone.mergeDraft("a", watch.draft["a"]!))
        XCTAssertTrue(phone.draft["a"]!.entries["bench"]!.sets[0].done)
        // старое изменение не перетирает новое
        var stale = watch.draft["a"]!
        stale.entries["bench"]!.sets[0].done = false
        stale.entries["bench"]!.mod = 1
        XCTAssertFalse(phone.mergeDraft("a", stale))
    }

    func testDecodesSiteExport() throws {
        let json = """
        {"program":{"days":[{"id":"wed","name":"Среда","weekday":3,"exercises":[{"id":"bench","name":"Жим лёжа","sets":3,"reps":"8-10","kind":"free","equipment":"barbell","weight":25,"note":"","rest":120},{"id":"crunch","name":"Скручивания","sets":3,"reps":"15-20","kind":"body","equipment":null,"weight":"","note":""}]}]},
         "sessions":[{"id":"x","date":"2026-10-15T10:00:00.000Z","dayId":"wed","dayName":"Среда","entries":[{"exId":"bench","name":"Жим","kind":"free","equipment":"barbell","sets":[{"w":25,"r":10},{"w":"","r":9}]}]}],
         "deleted":{"y":1729000000000},"settings":{"rest":90,"sound":true,"hintDismissed":true},"programUpdatedAt":0,"settingsUpdatedAt":1729000000000.0}
        """
        let p = try JSON.decoder.decode(SyncPayload.self, from: Data(json.utf8))
        XCTAssertEqual(p.program.days[0].exercises[0].weight.value, 25)
        XCTAssertNil(p.program.days[0].exercises[1].weight.value)
        XCTAssertNil(p.program.days[0].exercises[1].rest)
        XCTAssertNil(p.sessions[0].entries[0].sets[1].w.value)
        XCTAssertEqual(p.deleted["y"], 1_729_000_000_000)
        XCTAssertEqual(p.settingsUpdatedAt, 1_729_000_000_000)
        var d = AppData()
        d.merge(remote: p)
        XCTAssertEqual(d.program.days[0].name, "День А", "переименование дней")
        XCTAssertEqual(d.sessions[0].dayName, "День А")
        // обратно пишем пустую строку и null, как сайт
        let out = String(data: try JSON.encoder.encode(d.payload), encoding: .utf8)!
        XCTAssertTrue(out.contains("\"w\":\"\""))
        XCTAssertTrue(out.contains("\"equipment\":null"))
    }

    func testProgramShape() {
        let p = Logic.defaultProgram()
        XCTAssertEqual(p.days.map(\.id), ["a", "b", "c"])
        for d in p.days {
            XCTAssertEqual(Set(d.exercises.map(\.id)).count, d.exercises.count, "id упражнений в дне уникальны")
            XCTAssertTrue(d.exercises.allSatisfy { $0.rest != nil })
        }
        XCTAssertEqual(ex(AppData(), "bench").weight.value, 45)
    }

    @MainActor
    func testSupersetOrderAndRest() {
        let name = "test-\(UUID().uuidString).json"
        let store = Store(fileName: name)
        store.data = AppData()
        store.data.programVersion = Logic.programVersion
        // A: жим и присед — обычные подходы, затем суперсет тяга блока ↔ жим гантелей
        for exId in ["bench", "squat"] { for i in 0..<3 { store.toggle("a", exId, i) } }
        XCTAssertEqual(store.nextUp("a")?.ex.id, "lat-pulldown")
        XCTAssertEqual(store.toggle("a", "lat-pulldown", 0), 0, "внутри круга без отдыха")
        XCTAssertNil(store.restEnd("a"))
        XCTAssertEqual(store.nextUp("a")?.ex.id, "ohp")
        XCTAssertEqual(store.toggle("a", "ohp", 0), 90, "после круга — отдых")
        XCTAssertEqual(store.nextUp("a").map { "\($0.ex.id)#\($0.set)" }, "lat-pulldown#1")
        // трисет в C: махи → планка → кисти → снова махи
        for exId in ["leg-press", "pull-up"] { for i in 0..<3 { store.toggle("c", exId, i) } }
        for exId in ["db-bench", "cable-row", "incline-curl", "dips"] { for i in 0..<3 { store.toggle("c", exId, i) } }
        XCTAssertEqual(store.nextUp("c")?.ex.id, "lateral-raise")
        store.toggle("c", "lateral-raise", 0)
        XCTAssertEqual(store.nextUp("c")?.ex.id, "side-plank")
        store.toggle("c", "side-plank", 0)
        XCTAssertEqual(store.nextUp("c")?.ex.id, "wrist-curl")
        XCTAssertGreaterThan(store.toggle("c", "wrist-curl", 0), 0)
        XCTAssertEqual(store.nextUp("c")?.ex.id, "lateral-raise")
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
    }

    @MainActor
    func testOldProgramIsReplaced() throws {
        let name = "test-\(UUID().uuidString).json"
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
        var old = AppData(program: Program(days: [Day(id: "wed", name: "День А", exercises: [Exercise(id: "bench", name: "Жим", reps: "8-10", kind: .free)])]))
        old.programUpdatedAt = 1000
        old.sessions = [session("s1", daysAgo: 3, day: "wed", [bench(25, [10, 10, 10])])]
        try JSON.encoder.encode(old).write(to: url)
        let store = Store(fileName: name)
        XCTAssertEqual(store.data.program.days.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(store.data.sessions.map(\.id), ["s1"], "история сохранилась")
        XCTAssertGreaterThan(store.data.programUpdatedAt, 1000, "новая программа уйдёт в Gist")
        // повторный запуск не трогает программу, изменённую пользователем
        store.data.program.days[0].exercises[0].sets = 5
        store.save()
        XCTAssertEqual(Store(fileName: name).data.program.days[0].exercises[0].sets, 5)
        try? FileManager.default.removeItem(at: url)
    }

    /// У каждого упражнения программы есть фото, и все кадры (с вариантами) лежат в каталоге ассетов.
    func testEveryExerciseHasFrames() {
        let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("iOS/Assets.xcassets/Exercises")
        for day in Logic.defaultProgram().days {
            for ex in day.exercises {
                XCTAssertNotNil(ExerciseLibrary.media(for: ex.id, equipment: ex.equipment), "нет фото: \(ex.id)")
                for m in ExerciseLibrary.gallery(for: ex.id, equipment: ex.equipment) + ExerciseLibrary.warmup {
                    for f in m.frames {
                        XCTAssertTrue(FileManager.default.fileExists(atPath: assets.appendingPathComponent("\(f).imageset/\(f).jpg").path), "нет кадра \(f)")
                    }
                }
            }
        }
        XCTAssertEqual(ExerciseLibrary.media(for: "squat", equipment: .barbell)?.slug, "back-squat")
        XCTAssertEqual(ExerciseLibrary.media(for: "squat", equipment: .dumbbell)?.slug, "goblet-squat")
    }

    func testEndDraftStopsOtherDevice() {
        var watch = AppData()
        let b = ex(watch, "bench")
        _ = watch.entryFor("a", b)
        watch.draft["a"]!.startedAt = nowMs() - 60_000
        watch.draft["a"]!.mod = nowMs() - 60_000
        XCTAssertTrue(watch.endDraft("a", at: nowMs()))
        XCTAssertNil(watch.draft["a"])
        XCTAssertNil(watch.draftStart("a"))
        // старый черновик с телефона не воскрешает тренировку
        var stale = Draft(startedAt: nowMs() - 60_000)
        stale.mod = nowMs() - 60_000
        XCTAssertFalse(watch.mergeDraft("a", stale))
        XCTAssertNil(watch.draft["a"])
    }
}
