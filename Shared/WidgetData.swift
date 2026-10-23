import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Что показывают виджеты: следующая и последняя тренировка, идущая тренировка.
struct WidgetSnapshot: Codable, Equatable {
    var nextDayName: String
    var nextExercises: Int
    var lastDate: String?
    var lastDayName: String?
    var activeDayName: String?
    var activeStartedAt: Millis?
    var done: Int = 0
    var total: Int = 0
}

/// Обмен с виджетами через общую папку приложения (App Group).
enum WidgetShare {
    static let group = "group.local.ctyzc.gym"
    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("widget.json")
    }

    static func read() -> WidgetSnapshot? {
        guard let url, let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSON.decoder.decode(WidgetSnapshot.self, from: raw)
    }

    static func snapshot(_ d: AppData) -> WidgetSnapshot {
        let next = d.day(d.nearestDayId())
        let active = d.program.days.first { d.draftStart($0.id) != nil }
        let p = active.map { d.dayProgress($0.id) }
        return WidgetSnapshot(nextDayName: next.name, nextExercises: next.exercises.count,
                              lastDate: d.sessions.first?.date, lastDayName: d.sessions.first?.dayName,
                              activeDayName: active?.name, activeStartedAt: active.flatMap { d.draftStart($0.id) },
                              done: p?.done ?? 0, total: p?.total ?? 0)
    }

    /// Пишет снимок и обновляет виджеты, только если он изменился.
    static func publish(_ d: AppData) {
        let s = snapshot(d)
        guard s != read(), let url, let raw = try? JSON.encoder.encode(s) else { return }
        try? raw.write(to: url, options: .atomic)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
