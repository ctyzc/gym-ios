import XCTest

final class LogicTests: XCTestCase {
    private func session(_ id: String, daysAgo: Int, day: String = "wed", _ entries: [Entry], updatedAt: Millis? = 1) -> Session {
        let d = Date().addingTimeInterval(Double(-daysAgo) * 86400)
        return Session(id: id, date: ISO.string(d), dayId: day, dayName: day == "wed" ? "День А" : "День Б",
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
        d.sessions = [session("a", daysAgo: 4, [bench(25, [10, 9, 8])])]
        let b = ex(d, "bench")
        let e = d.entryFor("wed", b)
        XCTAssertEqual((0..<3).map { d.targetReps(b, e, $0) }, [10, 10, 9])
        var heavier = e
        heavier.sets[0].w = 27.5
        XCTAssertEqual(d.targetReps(b, heavier, 0), 8, "вес вырос — нижняя граница")
        XCTAssertEqual(e.sets.map(\.w), [25, 25, 25], "веса подставлены с прошлого раза")
    }

    func testBumpSuggestion() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(25, [10, 10, 10])])]
        let b = ex(d, "bench")
        let s = d.suggestion(b, d.entryFor("wed", b))
        XCTAssertEqual(s?.weight, 27.5)
        XCTAssertEqual(s?.text, "Пора прибавить: 27.5 кг")
    }

    func testHoldWeightWhenHard() {
        var d = AppData()
        d.sessions = [session("a", daysAgo: 4, [bench(25, [10, 10, 10], feel: .hard)])]
        let b = ex(d, "bench")
        XCTAssertEqual(d.suggestion(b, d.entryFor("wed", b))?.text, "Закрепи этот вес")
    }

    func testStallDeload() {
        var d = AppData()
        d.sessions = [4, 11, 18].enumerated().map { i, n in session("s\(i)", daysAgo: n, [bench(40, [9, 8, 8], ex: "row")]) }
        let r = ex(d, "row")
        let s = d.suggestion(r, d.entryFor("wed", r))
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
        _ = d.entryFor("wed", b)
        let start = nowMs() - 600_000
        d.draft["wed"]!.startedAt = start
        for i in 0..<3 { d.draft["wed"]!.entries["bench"]!.sets[i].done = true; d.draft["wed"]!.entries["bench"]!.sets[i].r = 10; d.draft["wed"]!.entries["bench"]!.sets[i].t = start + Millis(i + 1) * 100_000 }
        let (s, cmp) = d.buildSession("wed")!
        XCTAssertEqual(s.entries.count, 1)
        XCTAssertEqual(s.entries[0].duration, 300)
        XCTAssertEqual(s.duration, 300)
        XCTAssertEqual(cmp[0].dir, .new)
    }

    func testAlternation() {
        var d = AppData()
        XCTAssertEqual(d.nearestDayId(), "wed")
        d.sessions = [session("a", daysAgo: 1, day: "wed", [])]
        XCTAssertEqual(d.nearestDayId(), "sun")
        d.draft["wed"] = Draft(startedAt: nowMs())
        XCTAssertEqual(d.nearestDayId(), "wed", "начатая тренировка важнее")
    }

    func testMergeThreeDevicesWithDeletion() throws {
        var a = AppData()
        a.sessions = [session("old1", daysAgo: 8, [bench(25, [10])])]
        var b = AppData()
        b.sessions = [session("b1", daysAgo: 3, day: "sun", [bench(30, [12], ex: "triceps", kind: .machine, eq: nil)])]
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
        _ = phone.entryFor("wed", b)
        var watch = phone
        watch.draft["wed"]!.entries["bench"]!.sets[0].done = true
        watch.draft["wed"]!.entries["bench"]!.mod = nowMs() + 10
        XCTAssertTrue(phone.mergeDraft("wed", watch.draft["wed"]!))
        XCTAssertTrue(phone.draft["wed"]!.entries["bench"]!.sets[0].done)
        // старое изменение не перетирает новое
        var stale = watch.draft["wed"]!
        stale.entries["bench"]!.sets[0].done = false
        stale.entries["bench"]!.mod = 1
        XCTAssertFalse(phone.mergeDraft("wed", stale))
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

    func testEndDraftStopsOtherDevice() {
        var watch = AppData()
        let b = ex(watch, "bench")
        _ = watch.entryFor("wed", b)
        watch.draft["wed"]!.startedAt = nowMs() - 60_000
        watch.draft["wed"]!.mod = nowMs() - 60_000
        XCTAssertTrue(watch.endDraft("wed", at: nowMs()))
        XCTAssertNil(watch.draft["wed"])
        XCTAssertNil(watch.draftStart("wed"))
        // старый черновик с телефона не воскрешает тренировку
        var stale = Draft(startedAt: nowMs() - 60_000)
        stale.mod = nowMs() - 60_000
        XCTAssertFalse(watch.mergeDraft("wed", stale))
        XCTAssertNil(watch.draft["wed"])
    }
}
