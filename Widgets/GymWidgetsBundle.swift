import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct GymWidgetsBundle: WidgetBundle {
    var body: some Widget { WorkoutLiveActivity() }
}

private let lime = Color(red: 198 / 255, green: 244 / 255, blue: 50 / 255)
private let muted = Color(red: 139 / 255, green: 146 / 255, blue: 161 / 255)

/// Таймер: обратный отсчёт отдыха или время тренировки. Тикает сам, без обновлений из приложения.
private struct Clock: View {
    let state: WorkoutAttributes.ContentState
    var body: some View {
        if let end = state.restEnd, end > .now {
            Text(timerInterval: (state.restStart ?? .now)...end, countsDown: true)
        } else {
            Text(timerInterval: state.startedAt...Date.distantFuture, countsDown: false)
        }
    }
}

private func resting(_ s: WorkoutAttributes.ContentState) -> Bool { (s.restEnd ?? .distantPast) > .now }

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutAttributes.self) { ctx in
            LockScreenView(ctx: ctx)
                .activityBackgroundTint(Color(red: 0.08, green: 0.09, blue: 0.11))
                .activitySystemActionForegroundColor(lime)
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(resting(ctx.state) ? "Отдых" : ctx.attributes.dayName).font(.caption).foregroundStyle(muted)
                        Clock(state: ctx.state).font(.title.monospacedDigit().weight(.heavy)).foregroundStyle(lime)
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Подходы").font(.caption).foregroundStyle(muted)
                        Text("\(ctx.state.done)/\(ctx.state.total)").font(.title2.monospacedDigit().weight(.bold))
                    }
                    .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(ctx.state.exercise).font(.headline).lineLimit(1)
                            Text(ctx.state.detail).font(.subheadline).foregroundStyle(muted).lineLimit(1)
                        }
                        Buttons(ctx: ctx)
                    }
                }
            } compactLeading: {
                Image(systemName: resting(ctx.state) ? "timer" : "dumbbell.fill").foregroundStyle(lime)
            } compactTrailing: {
                Clock(state: ctx.state)
                    .font(.caption.monospacedDigit().weight(.semibold))
                    .foregroundStyle(resting(ctx.state) ? lime : .white)
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: resting(ctx.state) ? "timer" : "dumbbell.fill").foregroundStyle(lime)
            }
            .keylineTint(lime)
        }
    }
}

private struct Buttons: View {
    let ctx: ActivityViewContext<WorkoutAttributes>
    var body: some View {
        HStack(spacing: 8) {
            if resting(ctx.state) {
                Button(intent: AddRestIntent()) { Text("+30 с").frame(maxWidth: .infinity) }
                    .tint(.gray)
                Button(intent: SkipRestIntent()) { Text("Дальше").frame(maxWidth: .infinity) }
                    .tint(.gray)
            }
            if ctx.state.done < ctx.state.total {
                Button(intent: CompleteSetIntent()) {
                    Label("Подход", systemImage: "checkmark").frame(maxWidth: .infinity)
                }
                .tint(lime)
                .foregroundStyle(.black)
            }
        }
        .buttonStyle(.borderedProminent)
        .font(.subheadline.weight(.semibold))
    }
}

private struct LockScreenView: View {
    let ctx: ActivityViewContext<WorkoutAttributes>
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(resting(ctx.state) ? "Отдых" : ctx.attributes.dayName).font(.caption).foregroundStyle(muted)
                    Clock(state: ctx.state).font(.largeTitle.monospacedDigit().weight(.heavy)).foregroundStyle(lime)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Подходы").font(.caption).foregroundStyle(muted)
                    Text("\(ctx.state.done)/\(ctx.state.total)").font(.title2.monospacedDigit().weight(.bold)).foregroundStyle(.white)
                }
            }
            if let start = ctx.state.restStart, let end = ctx.state.restEnd, end > .now {
                ProgressView(timerInterval: start...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(lime)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(ctx.state.exercise).font(.headline).foregroundStyle(.white).lineLimit(1)
                Text(ctx.state.detail).font(.subheadline).foregroundStyle(muted).lineLimit(1)
            }
            Buttons(ctx: ctx)
        }
        .padding(16)
    }
}
