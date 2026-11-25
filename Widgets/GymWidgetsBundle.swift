import SwiftUI
import WidgetKit
import ActivityKit
import AppIntents

@main
struct GymWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
        NextWorkoutWidget()
    }
}

private let lime = Color(red: 0.96, green: 0.965, blue: 0.975)  // акцент как в IMusic: белый
private let muted = Color(red: 0.58, green: 0.6, blue: 0.65)
private let chip = Color.white.opacity(0.12)

private func fmt(_ v: Double) -> String {
    let r = (v * 10).rounded() / 10
    return r == r.rounded() ? String(Int(r)) : String(r)
}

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
                .activityBackgroundTint(Color(red: 0.035, green: 0.039, blue: 0.051))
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
                        Actions(ctx: ctx)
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

/// Кнопки отдыха и отметки подхода.
private struct Actions: View {
    let ctx: ActivityViewContext<WorkoutAttributes>
    var body: some View {
        HStack(spacing: 6) {
            if resting(ctx.state) {
                Button(intent: AddRestIntent()) { Text("+30 с").frame(maxWidth: .infinity) }
                    .tint(chip)
                Button(intent: SkipRestIntent()) { Text("Дальше").frame(maxWidth: .infinity) }
                    .tint(chip)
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
        .buttonBorderShape(.capsule)
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
    }
}

/// «− 70 кг +» — меняет значение текущего подхода.
private struct ValueStepper<Down: AppIntent, Up: AppIntent>: View {
    let value: String
    let unit: String
    let down: Down
    let up: Up
    var body: some View {
        HStack(spacing: 0) {
            Button(intent: down) { Image(systemName: "minus").frame(width: 30, height: 30) }
            VStack(spacing: -2) {
                Text(value).font(.title3.monospacedDigit().weight(.bold)).foregroundStyle(.white)
                Text(unit).font(.caption2).foregroundStyle(muted)
            }
            .frame(maxWidth: .infinity)
            Button(intent: up) { Image(systemName: "plus").frame(width: 30, height: 30) }
        }
        .buttonStyle(.plain)
        .font(.subheadline.weight(.bold))
        .foregroundStyle(lime)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(chip, in: Capsule())
    }
}

private struct LockScreenView: View {
    let ctx: ActivityViewContext<WorkoutAttributes>
    var body: some View {
        let s = ctx.state
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(resting(s) ? "Отдых" : ctx.attributes.dayName).font(.caption2).foregroundStyle(muted)
                    Clock(state: s).font(.title.monospacedDigit().weight(.heavy)).foregroundStyle(lime)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(width: 92, alignment: .leading)
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.exercise).font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1)
                    Text(s.setLabel.isEmpty ? s.detail : "\(s.setLabel) · всего \(s.done)/\(s.total)")
                        .font(.caption).foregroundStyle(muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            if s.done < s.total, !s.setLabel.isEmpty {
                HStack(spacing: 8) {
                    if let w = s.weight {
                        ValueStepper(value: fmt(w), unit: s.unit, down: WeightDownIntent(), up: WeightUpIntent())
                    }
                    ValueStepper(value: s.reps.map(String.init) ?? "–", unit: "повт", down: RepsDownIntent(), up: RepsUpIntent())
                }
            }
            Actions(ctx: ctx)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
