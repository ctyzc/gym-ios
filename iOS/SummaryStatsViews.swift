import SwiftUI
import Charts

struct SummaryData: Identifiable {
    let session: Session
    let comparisons: [Comparison]
    var id: String { session.id }
}

struct SummaryView: View {
    let data: SummaryData
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = data.session
        let up = data.comparisons.filter { $0.dir == .up }.count
        let records = data.comparisons.filter(\.record).count
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Тренировка завершена 💪").font(.system(size: 22, weight: .heavy)).padding(.bottom, 14)
                HStack(spacing: 8) {
                    Tile(title: "Время", value: s.duration.map { Format.dur(Double($0)) } ?? "—")
                    Tile(title: "Подходов", value: "\(s.entries.reduce(0) { $0 + $1.sets.count })")
                    Tile(title: "Лучше", value: "\(up)", unit: "из \(data.comparisons.count)")
                }
                if records > 0 { Text("Новых рекордов: \(records)").font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 10) }
                VStack(spacing: 0) {
                    ForEach(Array(s.entries.enumerated()), id: \.offset) { i, e in
                        let c = data.comparisons[i]
                        Divider().overlay(Theme.line)
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(.subheadline.weight(.semibold))
                                Text(Format.sets(e.kind, e.sets)).font(.subheadline.monospacedDigit()).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(c.text).font(.subheadline.weight(c.dir == .up || c.dir == .down ? .bold : .semibold).monospacedDigit())
                                    .foregroundStyle(c.dir == .up ? Theme.accent : c.dir == .down ? Theme.text : Theme.muted)
                                if c.record {
                                    Text("рекорд").font(.caption.weight(.heavy)).foregroundStyle(Theme.onAccent)
                                        .padding(.horizontal, 8).padding(.vertical, 1).background(Theme.accent, in: Capsule())
                                }
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
                .padding(.top, 14)
                Text("Сравнение с прошлой тренировкой на том же снаряде.").font(.footnote).foregroundStyle(Theme.muted).padding(.top, 8)
                PrimaryButton(title: "Готово") { dismiss() }.padding(.top, 18)
            }
            .padding(20)
        }
        .presentationBackground(.regularMaterial)
        .presentationDetents([.large])
    }
}

struct StatsTarget: Identifiable {
    enum Metric { case result, time }
    let dayId: String
    let exId: String
    var metric: Metric
    var id: String { exId }
}

struct StatsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var target: StatsTarget
    @State private var equipment: Equipment?
    @State private var selected: Int?

    private struct Point: Identifiable { let i: Int; let date: Date; let iso: String; let v: Double; let label: String; var id: Int { i } }

    var body: some View {
        let day = store.day(target.dayId)
        let ex = day.exercises.first { $0.id == target.exId } ?? day.exercises[0]
        let eq = equipment ?? store.entry(target.dayId, ex).equipment
        let time = target.metric == .time
        let (pts, unit, caption) = points(ex, eq, time)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Segmented(items: [(StatsTarget.Metric.result, "Результат"), (.time, "Время")], selection: target.metric, small: true) {
                        target.metric = $0; selected = nil
                    }
                    if let opts = ex.options, !time {
                        Segmented(items: opts.map { ($0, Format.eqLabel(ex.kind, $0)) }, selection: eq, small: true) { equipment = $0; selected = nil }
                    }
                    if pts.isEmpty {
                        Text(time ? "Времени пока нет. Оно считается, если перед первым подходом нажать «Начать тренировку»."
                                  : "Пока нет данных. График появится после первой завершённой тренировки.")
                            .font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 8)
                    } else {
                        let best = pts.map(\.v).max()!
                        let lastV = pts.last!.v
                        let avg = pts.map(\.v).reduce(0, +) / Double(pts.count)
                        let sel = pts[min(selected ?? pts.count - 1, pts.count - 1)]
                        HStack(spacing: 8) {
                            if time {
                                Tile(title: "В среднем", value: Format.dur(avg * 60))
                                Tile(title: "Последний", value: Format.dur(lastV * 60))
                            } else {
                                Tile(title: "Рекорд", value: Format.num(best), unit: unit)
                                let delta = lastV - pts[0].v
                                Tile(title: "С начала", value: (delta > 0 ? "+" : "") + Format.num(delta), unit: unit)
                            }
                            Tile(title: "Тренировок", value: "\(pts.count)")
                        }
                        Chart(pts) { p in
                            LineMark(x: .value("Тренировка", p.i), y: .value(unit, p.v))
                                .foregroundStyle(Theme.accent).lineStyle(StrokeStyle(lineWidth: 2))
                            PointMark(x: .value("Тренировка", p.i), y: .value(unit, p.v))
                                .foregroundStyle(Theme.accent).symbolSize(p.i == sel.i ? 90 : 40)
                            if p.i == sel.i {
                                RuleMark(x: .value("Тренировка", p.i)).foregroundStyle(Theme.muted).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            }
                        }
                        .chartXAxis {
                            AxisMarks(values: pts.count > 1 ? [0, pts.count - 1] : [0]) { v in
                                AxisValueLabel { if let i = v.as(Int.self) { Text(Format.shortDate(pts[i].iso)) } }
                            }
                        }
                        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine().foregroundStyle(Theme.line); AxisValueLabel() } }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartXSelection(value: $selected)
                        .frame(height: 180)
                        Text("\(caption) · нажмите на точку").font(.caption).foregroundStyle(Theme.muted)
                        (Text(Format.date(sel.date, "dMMMMy") + ": ") + Text(sel.label).foregroundStyle(Theme.accent).bold())
                            .font(.subheadline.monospacedDigit())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
                        VStack(spacing: 0) {
                            ForEach(pts.suffix(8).reversed()) { q in
                                Divider().overlay(Theme.line)
                                HStack {
                                    Text(Format.shortDate(q.iso)).foregroundStyle(Theme.muted)
                                    Spacer()
                                    Text(q.label).foregroundStyle(!time && q.v == best ? Theme.accent : Theme.text).fontWeight(!time && q.v == best ? .bold : .regular)
                                }
                                .font(.subheadline.monospacedDigit()).padding(.vertical, 8)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .presentationBackground(.regularMaterial)
            .navigationTitle(ex.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Закрыть") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func points(_ ex: Exercise, _ eq: Equipment?, _ time: Bool) -> ([Point], String, String) {
        let d = store.data
        if time {
            let list = d.sessions.compactMap { s -> (String, Entry)? in
                guard let e = s.entries.first(where: { $0.exId == ex.id }), (e.duration ?? 0) > 0 else { return nil }
                return (s.date, e)
            }.reversed().suffix(30)
            let pts = list.enumerated().map { i, x in Point(i: i, date: ISO.parse(x.0) ?? .now, iso: x.0, v: Double(x.1.duration!) / 60, label: Format.dur(Double(x.1.duration!))) }
            return (pts, "мин", "Время на упражнение вместе с отдыхом, минуты")
        }
        let hist = Array(d.exHistory(ex.id, eq).suffix(30))
        let byWeight = ex.kind != .body && hist.contains { $0.entry.sets.contains { $0.w.number > 0 } }
        let unit = byWeight ? Format.unit(ex.kind, eq) : "повт"
        let pts = hist.enumerated().map { i, h in
            Point(i: i, date: ISO.parse(h.date) ?? .now, iso: h.date,
                  v: h.entry.sets.map { byWeight ? $0.w.number : $0.r.number }.max() ?? 0,
                  label: Format.sets(ex.kind, h.entry.sets))
        }
        return (pts, unit, byWeight ? "Лучший вес за тренировку, \(unit)" : "Лучший подход за тренировку, повторы")
    }
}
