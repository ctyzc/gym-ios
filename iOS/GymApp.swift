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
        Task { await PhoneHealth.requestAuthorization(); await PhoneHealth.fillBodyWeight(store) }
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
            case .sessions:
                sync.queue()
                Task { await PhoneHealth.fillBodyWeight(store) }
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
            case .weightUp, .weightDown, .repsUp, .repsDown:
                guard let (ex, i) = store.nextUp(day) else { return }
                let e = store.entry(day, ex)
                switch cmd {
                case .weightUp, .weightDown:
                    let step = ex.kind == .machine ? 2.5 : (e.equipment.flatMap { Logic.step[$0] } ?? 2.5)
                    let w = max(0, (e.sets[i].w ?? 0) + (cmd == .weightUp ? step : -step))
                    store.setWeight(day, ex.id, i, w > 0 ? w : nil)
                default:
                    let r = e.sets[i].r ?? store.data.targetReps(ex, e, i) ?? 0
                    store.setReps(day, ex.id, i, max(0, r + (cmd == .repsUp ? 1 : -1)))
                }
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
