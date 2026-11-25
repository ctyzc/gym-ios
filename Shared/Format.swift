import Foundation

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

enum Format {
    static func eqLabel(_ kind: Kind, _ eq: Equipment) -> String {
        switch eq {
        case .barbell: "Штанга"
        case .dumbbell: kind == .plate ? "Гантель" : "Гантели"
        case .plate: "Блин"
        }
    }

    static func kindLabel(_ kind: Kind) -> String {
        switch kind {
        case .free: "Штанга / гантели"
        case .plate: "Блин / гантель"
        case .machine: "Тренажёр"
        case .body: "Свой вес"
        }
    }

    static func unit(_ kind: Kind, _ eq: Equipment?) -> String {
        kind == .free && eq == .dumbbell ? "кг/шт" : "кг"
    }

    /// 25 → «25», 27.5 → «27.5» (как fmtNum на сайте)
    static func num(_ v: Double) -> String {
        let r = (v * 10).rounded() / 10
        return r == r.rounded() ? String(Int(r)) : String(r)
    }

    static func dur(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    static func minutes(_ seconds: Double) -> String {
        seconds >= 3600
            ? "\(Int(seconds) / 3600) ч \(Int((seconds.truncatingRemainder(dividingBy: 3600) / 60).rounded())) мин"
            : "\(max(1, Int((seconds / 60).rounded()))) мин"
    }

    static func sets(_ kind: Kind, _ sets: [LoggedSet]) -> String {
        sets.map { s in
            kind == .body || s.w.value == nil ? Format.num(s.r.number) : "\(Format.num(s.w.number))×\(Format.num(s.r.number))"
        }.joined(separator: " · ")
    }

    private static let ru = Locale(identifier: "ru_RU")

    static func date(_ d: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = ru
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: d)
    }

    static func shortDate(_ iso: String) -> String { date(ISO.parse(iso) ?? Date(), "dMMM") }
    static func longDate(_ iso: String) -> String { date(ISO.parse(iso) ?? Date(), "EEdMMMMy") }

    /// Ключ дня как dkey() на сайте.
    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month! - 1)-\(c.day!)"
    }
}
