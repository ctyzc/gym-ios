import SwiftUI

/// Состояние нижней панели: свёрнута ли она при прокрутке.
@MainActor
@Observable
final class BarState {
    var collapsed = false
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var tab = 0
    @State private var dayId = ""
    @State private var bar = BarState()

    private static let tabs: [(id: Int, title: String, icon: String)] = [
        (0, "Тренировка", "dumbbell.fill"), (1, "История", "clock"), (2, "Программа", "slider.horizontal.3"),
    ]

    var body: some View {
        let active = store.data.program.days.first { store.started($0.id) != nil }?.id
        let shownDay = active ?? (dayId.isEmpty ? store.data.nearestDayId() : dayId)
        TabView(selection: $tab) {
            Tab(value: 0) {
                WorkoutView(dayId: Binding(get: { dayId.isEmpty ? store.data.nearestDayId() : dayId }, set: { dayId = $0 })) {
                    dayId = ""
                }
                .toolbar(.hidden, for: .tabBar)
            }
            Tab(value: 1) { HistoryView().toolbar(.hidden, for: .tabBar) }
            Tab(value: 2) { ProgramView().toolbar(.hidden, for: .tabBar) }
        }
        // Списки заканчиваются выше панели, но при прокрутке проходят под её стеклом.
        .contentMargins(.bottom, active != nil ? 132 : 76, for: .scrollContent)
        .overlay(alignment: .bottom) {
            BottomBar(tabs: Self.tabs, tab: $tab, activeDay: active)
        }
        .environment(bar)
        .animation(Motion.bar, value: active)
        .onChange(of: tab) { _, _ in withAnimation(Motion.bar) { bar.collapsed = false } }
        .task(id: coverKey(shownDay)) { updateBackground(shownDay, active: active != nil) }
        .onChange(of: active) { _, a in ThemeStore.shared.moving = a != nil }
        .onAppear { ThemeStore.shared.moving = active != nil }
        .onOpenURL { url in
            if url.host == "workout" { tab = 0 }
        }
    }

    /// Кадр, по которому красится фон: следующее упражнение показанного дня.
    private func coverName(_ day: String) -> String? {
        let ex = store.nextUp(day)?.ex ?? store.day(day).exercises.first
        guard let ex else { return nil }
        return ExerciseLibrary.media(for: ex.id, equipment: store.entry(day, ex).equipment)?.frames.first
    }
    private func coverKey(_ day: String) -> String { coverName(day) ?? "-" }
    private func updateBackground(_ day: String, active: Bool) {
        ThemeStore.shared.setCover(coverName(day))
        ThemeStore.shared.moving = active
    }
}

/// Нижняя панель: вкладки и над ними плашка текущей тренировки. При прокрутке вниз сворачивается в строку —
/// кнопка текущей вкладки и рядом плашка; при прокрутке вверх разворачивается обратно.
private struct BottomBar: View {
    @Environment(BarState.self) private var bar
    let tabs: [(id: Int, title: String, icon: String)]
    @Binding var tab: Int
    let activeDay: String?
    @Namespace private var space

    var body: some View {
        let collapsed = bar.collapsed && activeDay != nil
        let current = tabs.first { $0.id == tab } ?? tabs[0]
        VStack(spacing: 8) {
            if let day = activeDay, !collapsed {
                strip(day).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            HStack(spacing: 10) {
                if collapsed, let day = activeDay {
                    Button {
                        Haptics.tap()
                        withAnimation(Motion.bar) { bar.collapsed = false }
                    } label: {
                        Image(systemName: current.icon)
                            .font(.system(size: 19, weight: .medium))
                            .frame(width: 50, height: 50)
                            .glassShape(Circle(), legibility: 0.5, interactive: true)
                            .matchedGeometryEffect(id: "tabs", in: space)
                    }
                    .buttonStyle(PressableStyle(pressScale: 0.9))
                    .foregroundStyle(Theme.text)
                    strip(day)
                } else {
                    tabsView(current: current.id)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 2)
        .animation(Motion.bar, value: collapsed)
    }

    private func strip(_ day: String) -> some View {
        WorkoutStrip(dayId: day) { tab = 0 }
            .padding(.horizontal, 8)
            .frame(height: 50)
            .glassShape(Capsule(), legibility: 0.5, interactive: true)
            .matchedGeometryEffect(id: "strip", in: space)
    }

    private func tabsView(current: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.id) { entry in
                let selected = entry.id == current
                Button {
                    Haptics.select()
                    tab = entry.id
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: entry.icon).font(.system(size: 18, weight: .medium))
                        Text(entry.title).font(.system(size: 10, weight: .medium)).lineLimit(1)
                    }
                    .foregroundStyle(selected ? Theme.text : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background {
                        if selected { Capsule().fill(Color.white.opacity(0.1)).matchedGeometryEffect(id: "selected", in: space) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(pressScale: 0.94))
            }
        }
        .padding(5)
        .glassShape(Capsule(), legibility: 0.5, interactive: true)
        .matchedGeometryEffect(id: "tabs", in: space)
        .animation(Motion.quick, value: current)
    }
}

/// Плашка тренировки — как мини-плеер в IMusic: кадр следующего упражнения, во время отдыха — отсчёт.
private struct WorkoutStrip: View {
    @Environment(Store.self) private var store
    let dayId: String
    let open: () -> Void

    var body: some View {
        let next = store.nextUp(dayId)
        let rest = store.restEnd(dayId)
        let media = next.flatMap { ExerciseLibrary.media(for: $0.ex.id, equipment: store.entry(dayId, $0.ex).equipment) }
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    ExerciseThumb(media: media, size: 36, radius: 8)
                    VStack(alignment: .leading, spacing: 1) {
                        if let rest {
                            HStack(spacing: 6) {
                                Text("Отдых").foregroundStyle(Theme.muted)
                                Text(timerInterval: Date.now...rest, countsDown: true)
                                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Theme.text)
                            }
                            .font(.system(size: 14, weight: .medium))
                        } else {
                            Text(next?.ex.name ?? "Все подходы сделаны").font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        }
                        Text(next.map { "Дальше · подход \($0.set + 1) из \(store.entry(dayId, $0.ex).sets.count)" + (rest != nil ? " · \($0.ex.name)" : "") } ?? "Можно завершать")
                            .font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(pressScale: 0.97))
            if rest != nil {
                Button { Haptics.tap(); store.addRest(dayId) } label: { Text("+30").font(.system(size: 13, weight: .bold)) }
                    .buttonStyle(IconButtonStyle(size: 34))
                Button { Haptics.tap(); store.skipRest(dayId) } label: { Image(systemName: "forward.end.fill") }
                    .buttonStyle(IconButtonStyle(size: 34))
                    .accessibilityLabel("Пропустить отдых")
            } else if let next {
                Button {
                    Haptics.thud()
                    store.toggle(dayId, next.ex.id, next.set)
                } label: {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.accent))
                }
                .buttonStyle(PressableStyle(pressScale: 0.86))
                .accessibilityLabel("Подход выполнен")
            }
        }
        .foregroundStyle(Theme.text)
    }
}

/// Следит за направлением прокрутки: вниз — нижняя панель сворачивается, вверх — разворачивается.
private struct BarCollapseTracker: ViewModifier {
    @Environment(BarState.self) private var bar
    @State private var reference: CGFloat = 0

    func body(content: Content) -> some View {
        content.onScrollGeometryChange(for: CGFloat.self) { g in
            g.contentOffset.y + g.contentInsets.top
        } action: { _, offset in
            if offset <= 8 {
                set(false); reference = offset
            } else if !bar.collapsed {
                if offset > reference + 36 { set(true); reference = offset } else { reference = min(reference, offset) }
            } else {
                if offset < reference - 28 { set(false); reference = offset } else { reference = max(reference, offset) }
            }
        }
    }

    private func set(_ collapsed: Bool) {
        guard bar.collapsed != collapsed else { return }
        withAnimation(Motion.bar) { bar.collapsed = collapsed }
    }
}

extension View {
    /// Прокрутка этого списка сворачивает и разворачивает нижнюю панель.
    func tracksBarCollapse() -> some View { modifier(BarCollapseTracker()) }
}
