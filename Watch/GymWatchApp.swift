import HealthKit
import SwiftUI
import WatchKit

enum Route: Hashable {
    case workout(String)
    case exercise(String, String)
}

/// Навигация и действия, приходящие извне (кнопка действия, запуск с iPhone).
@MainActor
@Observable
final class WatchNav {
    static let shared = WatchNav()
    var path: [Route] = []
    var summary: SummaryInfo?
    @ObservationIgnored weak var store: Store?
    @ObservationIgnored private var pending: GymWorkoutDay?

    func attach(_ store: Store) {
        self.store = store
        if let p = pending { pending = nil; actionButton(p) }
    }

    /// Нажатие кнопки действия: начать тренировку или, если она уже идёт, отметить текущий подход.
    func actionButton(_ style: GymWorkoutDay) {
        guard let store else { pending = style; return }
        if let day = store.data.program.days.first(where: { store.started($0.id) != nil }) {
            if case .workout = path.last {} else if case .exercise = path.last {} else { path = [.workout(day.id)] }
            if style == .next, let (ex, i) = store.nextUp(day.id), WorkoutManager.shared.running {
                store.toggle(day.id, ex.id, i)
                WKInterfaceDevice.current().play(.success)
            }
            WorkoutManager.shared.start()
            store.markWatchHealth(day.id)
            return
        }
        let days = store.data.program.days
        let dayId: String
        switch style {
        case .next: dayId = store.data.nearestDayId()
        case .first: dayId = days[0].id
        case .second: dayId = days[min(1, days.count - 1)].id
        }
        start(dayId)
    }

    func start(_ dayId: String) {
        guard let store else { return }
        if store.started(dayId) == nil { store.start(dayId) }
        WorkoutManager.shared.start()
        store.markWatchHealth(dayId)
        path = [.workout(dayId)]
    }
}

struct SummaryInfo: Identifiable {
    let session: Session
    let comparisons: [Comparison]
    var id: String { session.id }
}

/// Запуск тренировки с iPhone («Начать тренировку» на телефоне открывает приложение на часах).
final class WatchAppDelegate: NSObject, WKApplicationDelegate {
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in WatchNav.shared.actionButton(.next) }
    }
}

@main
struct GymWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: WatchAppDelegate
    @State private var store = Store(fileName: "gym-watch.json")
    @State private var nav = WatchNav.shared

    var body: some Scene {
        WindowGroup {
            NavigationStack(path: $nav.path) {
                HomeView()
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case .workout(let d): WatchWorkoutView(dayId: d)
                        case .exercise(let d, let e): WatchExerciseView(dayId: d, exId: e)
                        }
                    }
            }
            .environment(store)
            .tint(WTheme.accent)
            .sheet(item: $nav.summary) { WatchSummaryView(info: $0) }
            .onOpenURL { _ in WatchNav.shared.actionButton(.next) }
            .task { wire() }
        }
    }

    private func wire() {
        let store = store
        store.onChange = { change in
            if case .draft(let day) = change {
                Link.shared.sendDraft(day)
                RestHaptics.update(store.restEnd(day))
            }
        }
        Link.shared.onRemote = { change in
            let active = store.data.program.days.first { store.started($0.id) != nil }
            if case .draft(let day) = change { RestHaptics.update(store.restEnd(day)) }
            // тренировку завершили на iPhone — заканчиваем и здесь
            if active == nil, WorkoutManager.shared.running {
                WorkoutManager.shared.end(save: true)
                WatchNav.shared.path = []
            }
        }
        Link.shared.activate(store)
        WatchNav.shared.attach(store)
        Task { await WorkoutManager.shared.requestAuthorization() }
    }
}
