import SwiftUI
import UserNotifications

@main
struct GymApp: App {
    @State private var store: Store
    @State private var sync: GistSync
    @Environment(\.scenePhase) private var phase
    private let notifications = NotificationDelegate()

    init() {
        let s = Store()
        _store = State(initialValue: s)
        _sync = State(initialValue: GistSync(store: s))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(sync)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .onAppear(perform: wire)
        }
        .onChange(of: phase) { _, p in
            if p == .active {
                Task { await sync.sync() }
                for d in store.data.program.days { LiveActivity.update(store, d.id) }
            }
            updateIdle()
        }
    }

    /// Связывает изменения данных с часами, Gist, Live Activity и уведомлениями.
    private func wire() {
        UNUserNotificationCenter.current().delegate = notifications
        RestAlert.requestPermission()
        let store = store, sync = sync
        let refresh: (String) -> Void = { day in
            LiveActivity.update(store, day)
            RestAlert.update(store, day)
            updateIdle()
        }
        store.onChange = { change in
            switch change {
            case .draft(let day):
                Link.shared.sendDraft(day)
                refresh(day)
            case .sessions, .program, .settings:
                Link.shared.sendSnapshot()
                sync.queue()
            }
        }
        Link.shared.onRemote = { change in
            switch change {
            case .draft(let day):
                refresh(day)
                LiveActivity.remindToOpen(store, day)
            case .sessions: sync.queue()
            default: break
            }
        }
        sync.onMerged = { Link.shared.sendSnapshot() }
        ActivityBridge.handler = { cmd in
            guard let day = store.data.program.days.first(where: { store.started($0.id) != nil })?.id else { return }
            switch cmd {
            case .addRest: store.addRest(day)
            case .skipRest: store.skipRest(day)
            case .completeSet: if let (ex, i) = store.nextUp(day) { store.toggle(day, ex.id, i) }
            }
        }
        Link.shared.activate(store)
        for d in store.data.program.days { LiveActivity.update(store, d.id) }
        Task { await sync.sync() }
    }

    /// Экран не гаснет, пока идёт тренировка.
    private func updateIdle() {
        let active = store.data.program.days.contains { store.started($0.id) != nil }
        UIApplication.shared.isIdleTimerDisabled = active && phase == .active
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = 0
    @State private var dayId = ""

    var body: some View {
        TabView(selection: $tab) {
            Tab("Тренировка", systemImage: "dumbbell", value: 0) {
                WorkoutView(dayId: Binding(get: { dayId.isEmpty ? store.data.nearestDayId() : dayId }, set: { dayId = $0 })) {
                    dayId = ""
                }
            }
            Tab("История", systemImage: "clock", value: 1) { HistoryView() }
            Tab("Программа", systemImage: "slider.horizontal.3", value: 2) { ProgramView() }
        }
        .onOpenURL { url in
            if url.host == "workout" { tab = 0 }
        }
    }
}
