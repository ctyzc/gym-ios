import SwiftUI
import WidgetKit

/// Виджет «Следующая тренировка»: экран «Домой» и экран блокировки iPhone, Smart Stack и циферблат часов.
struct NextWorkoutEntry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot?
}

struct NextWorkoutProvider: TimelineProvider {
    private static let sample = WidgetSnapshot(nextDayName: "День Б", nextExercises: 9, lastDate: ISO.string(Date().addingTimeInterval(-3 * 86400)), lastDayName: "День А")
    func placeholder(in context: Context) -> NextWorkoutEntry { NextWorkoutEntry(date: .now, snap: Self.sample) }
    func getSnapshot(in context: Context, completion: @escaping (NextWorkoutEntry) -> Void) {
        completion(NextWorkoutEntry(date: .now, snap: WidgetShare.read() ?? Self.sample))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<NextWorkoutEntry>) -> Void) {
        // приложение обновляет виджет само; раз в час — чтобы «N дн. назад» не устаревало
        completion(Timeline(entries: [NextWorkoutEntry(date: .now, snap: WidgetShare.read())], policy: .after(.now.addingTimeInterval(3600))))
    }
}

private let lime = Color(red: 198 / 255, green: 244 / 255, blue: 50 / 255)
private let muted = Color(red: 139 / 255, green: 146 / 255, blue: 161 / 255)

private func ago(_ iso: String?) -> String? {
    guard let iso, let d = ISO.parse(iso) else { return nil }
    let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: d), to: Calendar.current.startOfDay(for: .now)).day ?? 0
    switch days {
    case 0: return "сегодня"
    case 1: return "вчера"
    default: return "\(days) дн. назад"
    }
}

struct NextWorkoutView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextWorkoutEntry

    var body: some View {
        let s = entry.snap
        Group {
            switch family {
            #if os(watchOS) || os(iOS)
            case .accessoryCircular: circular(s)
            case .accessoryRectangular: rectangular(s)
            case .accessoryInline: inline(s)
            #endif
            default: tile(s)
            }
        }
        .widgetURL(URL(string: "gym://workout"))
    }

    private var showCount: Bool {
        #if os(iOS)
        family != .systemSmall
        #else
        true
        #endif
    }

    private func started(_ s: WidgetSnapshot) -> Date? {
        s.activeStartedAt.map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }

    @ViewBuilder private func tile(_ s: WidgetSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "dumbbell.fill").foregroundStyle(lime)
                Spacer()
                if let s, let a = started(s) {
                    Text(a, style: .timer).font(.caption.monospacedDigit().weight(.semibold)).foregroundStyle(lime)
                        .multilineTextAlignment(.trailing)
                }
            }
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                mainInfo(s)
                Spacer(minLength: 8)
                if wide, let s, let last = s.lastDayName, let a = ago(s.lastDate) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Последняя").font(.caption2).foregroundStyle(muted)
                        Text(last).font(.headline).foregroundStyle(.white)
                        Text(a).font(.caption2).foregroundStyle(muted)
                    }
                }
            }
        }
        .containerBackground(for: .widget) { Color(red: 11 / 255, green: 12 / 255, blue: 15 / 255) }
    }

    @ViewBuilder private func mainInfo(_ s: WidgetSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let s, let active = s.activeDayName {
                Text("Идёт").font(.caption2).foregroundStyle(muted)
                Text(active).font(.title3.weight(.heavy)).foregroundStyle(.white)
                Text("\(s.done) из \(s.total) подходов").font(.caption2).foregroundStyle(muted)
            } else {
                Text("Следующая").font(.caption2).foregroundStyle(muted)
                Text(s?.nextDayName ?? "Gym").font(.title3.weight(.heavy)).foregroundStyle(.white)
                if showCount, let s { Text("\(s.nextExercises) упражнений").font(.caption2).foregroundStyle(muted) }
                if !wide, let s, let a = ago(s.lastDate) {
                    Text("Последняя \(a)").font(.caption2).foregroundStyle(muted).lineLimit(1)
                } else if s?.lastDate == nil {
                    Text("Нажмите, чтобы начать").font(.caption2).foregroundStyle(muted)
                }
            }
        }
    }

    private var wide: Bool {
        #if os(iOS)
        family == .systemMedium
        #else
        false
        #endif
    }

    @ViewBuilder private func rectangular(_ s: WidgetSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "dumbbell.fill").foregroundStyle(lime)
                Text(s?.activeDayName != nil ? "Идёт тренировка" : "Gym").font(.caption2.weight(.semibold))
            }
            if let s, let active = s.activeDayName, let a = started(s) {
                Text(active).font(.headline)
                HStack(spacing: 4) {
                    Text(a, style: .timer).monospacedDigit()
                    Text("· \(s.done)/\(s.total)")
                }
                .font(.caption2)
            } else {
                Text("Следующая: \(s?.nextDayName ?? "—")").font(.headline).lineLimit(1)
                Text(ago(s?.lastDate).map { "последняя \($0)" } ?? "нажмите, чтобы начать").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder private func circular(_ s: WidgetSnapshot?) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: "dumbbell.fill").font(.caption)
                Text(String((s?.activeDayName ?? s?.nextDayName ?? "А").last ?? "А")).font(.title3.weight(.heavy))
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    @ViewBuilder private func inline(_ s: WidgetSnapshot?) -> some View {
        Text(s?.activeDayName.map { "Идёт: \($0)" } ?? "Следующая: \(s?.nextDayName ?? "—")")
            .containerBackground(for: .widget) { Color.clear }
    }
}

struct NextWorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "next-workout", provider: NextWorkoutProvider()) { NextWorkoutView(entry: $0) }
            .configurationDisplayName("Следующая тренировка")
            .description("Какая тренировка следующая и когда была последняя. Нажмите — откроется Gym.")
            #if os(watchOS)
            .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
            #else
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
            #endif
    }
}
