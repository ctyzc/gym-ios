import AppIntents
import Foundation

/// Какую тренировку начинать с кнопки действия или команды.
enum GymWorkoutDay: String, AppEnum {
    case next, first, second

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Тренировка"
    static let caseDisplayRepresentations: [GymWorkoutDay: DisplayRepresentation] = [
        .next: "Следующая тренировка",
        .first: "День А",
        .second: "День Б",
    ]
}

/// Оранжевая кнопка Ultra: «Кнопка действия» → «Тренировка» → Gym.
/// Первое нажатие начинает тренировку, следующие отмечают текущий подход.
struct StartGymWorkoutIntent: StartWorkoutIntent {
    static let title: LocalizedStringResource = "Начать тренировку Gym"
    @Parameter(title: "Тренировка") var workoutStyle: GymWorkoutDay

    static var suggestedWorkouts: [StartGymWorkoutIntent] { [StartGymWorkoutIntent(style: .next)] }

    var displayRepresentation: DisplayRepresentation {
        GymWorkoutDay.caseDisplayRepresentations[workoutStyle] ?? "Тренировка"
    }

    init() { workoutStyle = .next }

    func perform() async throws -> some IntentResult {
        let style = workoutStyle
        await MainActor.run { WatchNav.shared.actionButton(style) }
        return .result()
    }
}

/// То же как быстрая команда: «Кнопка действия» → «Быстрая команда» → «Начать тренировку Gym».
struct OpenGymWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Начать тренировку Gym"
    static let description = IntentDescription("Открывает Gym на часах и начинает следующую тренировку. Если тренировка уже идёт — отмечает текущий подход.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        await MainActor.run { WatchNav.shared.actionButton(.next) }
        return .result()
    }
}

struct GymShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenGymWorkoutIntent(),
                    phrases: ["Начать тренировку в \(.applicationName)", "Тренировка \(.applicationName)"],
                    shortTitle: "Начать тренировку",
                    systemImageName: "dumbbell.fill")
    }
}
