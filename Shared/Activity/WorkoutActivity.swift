import Foundation
import AppIntents
#if canImport(ActivityKit)
import ActivityKit

/// Live Activity тренировки: экран блокировки и Dynamic Island.
struct WorkoutAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var restStart: Date?
        var restEnd: Date?
        var exercise: String      // что делать дальше
        var detail: String        // «Подход 2 из 3 · 25 кг × 10»
        var done: Int
        var total: Int
        var setLabel: String = ""   // «Подход 2 из 3»
        var weight: Double?         // вес текущего подхода (nil — упражнение без веса)
        var unit: String = "кг"
        var reps: Int?              // повторы текущего подхода (или цель)
    }
    var dayId: String
    var dayName: String
}
#endif

/// Кнопки Live Activity выполняются в процессе приложения; само приложение подставляет обработчик.
/// Тренировка идёт одна, поэтому кнопки действуют на неё без параметров.
enum ActivityCommand: Sendable { case addRest, skipRest, completeSet, weightUp, weightDown, repsUp, repsDown }

enum ActivityBridge {
    nonisolated(unsafe) static var handler: (@MainActor (ActivityCommand) -> Void)?
}

#if os(iOS)
struct AddRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Добавить 30 секунд отдыха"
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { ActivityBridge.handler?(.addRest) }
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Пропустить отдых"
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { ActivityBridge.handler?(.skipRest) }
        return .result()
    }
}

struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Подход выполнен"
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { ActivityBridge.handler?(.completeSet) }
        return .result()
    }
}

// Вес и повторы текущего подхода прямо с экрана блокировки
struct WeightUpIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Прибавить вес"
    init() {}
    func perform() async throws -> some IntentResult { await MainActor.run { ActivityBridge.handler?(.weightUp) }; return .result() }
}
struct WeightDownIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Убавить вес"
    init() {}
    func perform() async throws -> some IntentResult { await MainActor.run { ActivityBridge.handler?(.weightDown) }; return .result() }
}
struct RepsUpIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Больше повторов"
    init() {}
    func perform() async throws -> some IntentResult { await MainActor.run { ActivityBridge.handler?(.repsUp) }; return .result() }
}
struct RepsDownIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Меньше повторов"
    init() {}
    func perform() async throws -> some IntentResult { await MainActor.run { ActivityBridge.handler?(.repsDown) }; return .result() }
}
#endif
