import Foundation

// Формат данных совпадает с сайтом (index.html), чтобы оба синхронизировались через один Gist.

typealias Millis = Int64

func nowMs() -> Millis { Millis(Date().timeIntervalSince1970 * 1000) }

enum Kind: String, Codable, CaseIterable, Sendable {
    case free, plate, machine, body
}

enum Equipment: String, Codable, CaseIterable, Sendable {
    case barbell, dumbbell, plate
}

enum Feel: String, Codable, CaseIterable, Sendable {
    case easy, ok, hard
    var label: String {
        switch self { case .easy: "Легко"; case .ok: "Нормально"; case .hard: "Тяжело" }
    }
}

/// Число из JSON сайта: там бывает число, строка с числом или пустая строка.
struct Num: Codable, Hashable, Sendable, ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    var value: Double?
    init(_ value: Double?) { self.value = value }
    init(floatLiteral v: Double) { value = v }
    init(integerLiteral v: Int) { value = Double(v) }
    static let empty = Num(nil)

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { value = nil }
        else if let d = try? c.decode(Double.self) { value = d }
        else if let s = try? c.decode(String.self) { value = Double(s.replacingOccurrences(of: ",", with: ".")) }
        else { value = nil }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        if let v = value { try c.encode(v) } else { try c.encode("") }
    }
    var number: Double { value ?? 0 }
}

/// Метка времени в миллисекундах: на сайте это Date.now(), иногда бывает дробной или отсутствует.
private func decodeMs<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Millis? {
    if let i = try? c.decodeIfPresent(Int64.self, forKey: key) { return i }
    if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return Millis(d) }
    return nil
}

struct Exercise: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var sets: Int
    var reps: String
    var kind: Kind
    var equipment: Equipment?
    var weight: Num
    var note: String
    var rest: Int?
    /// Метка суперсета: упражнения дня с одной меткой делаются по кругу, отдых — после круга.
    var superset: String?

    var options: [Equipment]? { Logic.options[kind] }

    init(id: String, name: String, sets: Int = 3, reps: String, kind: Kind, equipment: Equipment? = nil,
         weight: Num = .empty, note: String = "", rest: Int? = nil, superset: String? = nil) {
        self.id = id; self.name = name; self.sets = sets; self.reps = reps; self.kind = kind
        self.equipment = equipment ?? Logic.options[kind]?.first
        self.weight = weight; self.note = note; self.rest = rest; self.superset = superset
    }

    enum CodingKeys: String, CodingKey { case id, name, sets, reps, kind, equipment, weight, note, rest, superset }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        sets = (try? c.decode(Int.self, forKey: .sets)) ?? Int((try? c.decode(Double.self, forKey: .sets)) ?? 3)
        if let s = try? c.decode(String.self, forKey: .reps) { reps = s }
        else if let n = try? c.decode(Int.self, forKey: .reps) { reps = String(n) } else { reps = "" }
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .free
        equipment = try? c.decodeIfPresent(Equipment.self, forKey: .equipment)
        weight = (try? c.decode(Num.self, forKey: .weight)) ?? .empty
        note = (try? c.decode(String.self, forKey: .note)) ?? ""
        rest = try? c.decodeIfPresent(Int.self, forKey: .rest)
        superset = try? c.decodeIfPresent(String.self, forKey: .superset)
    }
    // null пишется явно: сайт отличает отсутствие поля от null
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(sets, forKey: .sets)
        try c.encode(reps, forKey: .reps); try c.encode(kind, forKey: .kind); try c.encode(equipment, forKey: .equipment)
        try c.encode(weight, forKey: .weight); try c.encode(note, forKey: .note); try c.encode(rest, forKey: .rest)
        try c.encodeIfPresent(superset, forKey: .superset)
    }
}

struct Day: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var exercises: [Exercise]
}

struct Program: Codable, Hashable, Sendable {
    var days: [Day]
}

struct LoggedSet: Codable, Hashable, Sendable {
    var w: Num
    var r: Num
}

struct Entry: Codable, Hashable, Sendable {
    var exId: String
    var name: String
    var kind: Kind
    var equipment: Equipment?
    var sets: [LoggedSet]
    var feel: Feel?
    var duration: Int?

    enum CodingKeys: String, CodingKey { case exId, name, kind, equipment, sets, feel, duration }
    init(exId: String, name: String, kind: Kind, equipment: Equipment?, sets: [LoggedSet], feel: Feel? = nil, duration: Int? = nil) {
        self.exId = exId; self.name = name; self.kind = kind; self.equipment = equipment
        self.sets = sets; self.feel = feel; self.duration = duration
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exId = try c.decode(String.self, forKey: .exId)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .free
        equipment = try? c.decodeIfPresent(Equipment.self, forKey: .equipment)
        sets = (try? c.decode([LoggedSet].self, forKey: .sets)) ?? []
        feel = try? c.decodeIfPresent(Feel.self, forKey: .feel)
        duration = (try? c.decodeIfPresent(Int.self, forKey: .duration)) ?? (try? c.decodeIfPresent(Double.self, forKey: .duration)).flatMap { $0.map(Int.init) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(exId, forKey: .exId); try c.encode(name, forKey: .name); try c.encode(kind, forKey: .kind)
        try c.encode(equipment, forKey: .equipment); try c.encode(sets, forKey: .sets)
        try c.encode(feel, forKey: .feel); try c.encode(duration, forKey: .duration)
    }
}

struct Session: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var date: String          // ISO 8601, как toISOString() на сайте
    var dayId: String
    var dayName: String
    var entries: [Entry]
    var duration: Int?
    var note: String
    var updatedAt: Millis?
    var bodyWeight: Double?   // вес тела из «Здоровья» на момент тренировки

    enum CodingKeys: String, CodingKey { case id, date, dayId, dayName, entries, duration, note, updatedAt, bodyWeight }
    init(id: String, date: String, dayId: String, dayName: String, entries: [Entry], duration: Int?, note: String, updatedAt: Millis?) {
        self.id = id; self.date = date; self.dayId = dayId; self.dayName = dayName
        self.entries = entries; self.duration = duration; self.note = note; self.updatedAt = updatedAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        date = try c.decode(String.self, forKey: .date)
        dayId = (try? c.decode(String.self, forKey: .dayId)) ?? ""
        dayName = (try? c.decode(String.self, forKey: .dayName)) ?? ""
        entries = (try? c.decode([Entry].self, forKey: .entries)) ?? []
        duration = (try? c.decodeIfPresent(Int.self, forKey: .duration)) ?? (try? c.decodeIfPresent(Double.self, forKey: .duration)).flatMap { $0.map(Int.init) }
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
        updatedAt = decodeMs(c, .updatedAt)
        bodyWeight = try? c.decodeIfPresent(Double.self, forKey: .bodyWeight)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(date, forKey: .date); try c.encode(dayId, forKey: .dayId)
        try c.encode(dayName, forKey: .dayName); try c.encode(entries, forKey: .entries)
        try c.encode(duration, forKey: .duration); try c.encode(note, forKey: .note)
        try c.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try c.encodeIfPresent(bodyWeight, forKey: .bodyWeight)
    }

    var dateValue: Date { ISO.parse(date) ?? .distantPast }
}

/// Общие настройки (синхронизируются): отдых по умолчанию и звук.
struct SharedSettings: Codable, Hashable, Sendable {
    var rest: Int?
    var sound: Bool?
}

/// Содержимое файла в Gist и экспорта — то же, что syncPayload() на сайте.
struct SyncPayload: Codable, Sendable {
    var program: Program
    var programUpdatedAt: Millis
    var sessions: [Session]
    var deleted: [String: Millis]
    var settings: SharedSettings
    var settingsUpdatedAt: Millis
    var savedAt: String?

    enum CodingKeys: String, CodingKey { case program, programUpdatedAt, sessions, deleted, settings, settingsUpdatedAt, savedAt }
    init(program: Program, programUpdatedAt: Millis, sessions: [Session], deleted: [String: Millis], settings: SharedSettings, settingsUpdatedAt: Millis, savedAt: String? = nil) {
        self.program = program; self.programUpdatedAt = programUpdatedAt; self.sessions = sessions
        self.deleted = deleted; self.settings = settings; self.settingsUpdatedAt = settingsUpdatedAt; self.savedAt = savedAt
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        program = try c.decode(Program.self, forKey: .program)
        programUpdatedAt = decodeMs(c, .programUpdatedAt) ?? 0
        sessions = try c.decode([Session].self, forKey: .sessions)
        if let d = try? c.decode([String: Millis].self, forKey: .deleted) { deleted = d }
        else if let d = try? c.decode([String: Double].self, forKey: .deleted) { deleted = d.mapValues { Millis($0) } }
        else { deleted = [:] }
        settings = (try? c.decode(SharedSettings.self, forKey: .settings)) ?? SharedSettings()
        settingsUpdatedAt = decodeMs(c, .settingsUpdatedAt) ?? 0
        savedAt = try? c.decodeIfPresent(String.self, forKey: .savedAt)
    }
}

// MARK: - Текущая тренировка (черновик). Общая для iPhone и часов, на сайт не уходит.

struct DraftSet: Codable, Hashable, Sendable {
    var w: Double?
    var r: Int?
    var done: Bool = false
    var t: Millis?            // когда отмечен
}

struct DraftEntry: Codable, Hashable, Sendable {
    var equipment: Equipment?
    var sets: [DraftSet]
    var feel: Feel?
    var mod: Millis = 0       // последнее изменение — для слияния между устройствами
}

struct Draft: Codable, Hashable, Sendable {
    var startedAt: Millis?
    var note: String = ""
    var entries: [String: DraftEntry] = [:]
    var restEnd: Millis?      // конец текущего отдыха
    var restTotal: Int?       // на сколько секунд был запущен
    var mod: Millis = 0       // изменения startedAt / note / отдыха
    var hk: Bool?             // тренировку пишут в «Здоровье» часы
}

/// Всё, что хранится на устройстве.
struct AppData: Codable, Sendable {
    var program: Program
    var programUpdatedAt: Millis = 0
    var sessions: [Session] = []
    var deleted: [String: Millis] = [:]
    var settings = SharedSettings()
    var settingsUpdatedAt: Millis = 0
    var draft: [String: Draft] = [:]
    /// дни, тренировка которых завершена: черновики, изменённые раньше этого момента, отбрасываются при слиянии
    var finishedAt: [String: Millis] = [:]
    var lastBackup: Millis?
    /// Версия встроенной программы, до которой обновлена программа на устройстве.
    var programVersion: Int?

    init(program: Program = Logic.defaultProgram()) { self.program = program }

    var payload: SyncPayload {
        SyncPayload(program: program, programUpdatedAt: programUpdatedAt, sessions: sessions, deleted: deleted,
                    settings: settings, settingsUpdatedAt: settingsUpdatedAt)
    }
}

enum ISO {
    nonisolated(unsafe) private static let withMs: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()
    static func parse(_ s: String) -> Date? { withMs.date(from: s) ?? plain.date(from: s) }
    static func string(_ d: Date = Date()) -> String { withMs.string(from: d) }
}

enum JSON {
    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()
    static let pretty: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e }()
    static let decoder = JSONDecoder()
}
