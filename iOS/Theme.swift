import SwiftUI

/// Оформление в духе IMusic: спокойный чёрно-белый вид. Цветов здесь нет намеренно —
/// выделение делается яркостью и подложками, а фото упражнений остаются единственным цветным пятном.
enum Theme {
    /// Почти чёрный с лёгким холодным оттенком.
    static let bg = Color(red: 0.035, green: 0.039, blue: 0.051)
    /// Графитовые подложки: карточки, плашки.
    static let panel = Color(red: 0.094, green: 0.102, blue: 0.125)
    static let surface = panel
    /// Подложка внутри карточки: поля, ячейки.
    static let surface2 = Color.white.opacity(0.065)
    static let line = Color.white.opacity(0.08)
    static let text = Color(red: 0.96, green: 0.965, blue: 0.975)
    static let muted = Color(red: 0.58, green: 0.6, blue: 0.65)
    /// «Акцент» — просто белый: активные элементы выделяются яркостью.
    static let accent = Color(red: 0.96, green: 0.965, blue: 0.975)
    /// Текст и значки поверх акцента.
    static let onAccent = Color(red: 0.05, green: 0.055, blue: 0.07)
    static let accentDim = Color.white.opacity(0.12)
    static let danger = Color(red: 1, green: 0.45, blue: 0.45)
    static let radius: CGFloat = 22
}

struct Card<Content: View>: View {
    var highlighted = false
    @ViewBuilder var content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.panel.opacity(0.92), in: shape)
            .overlay(shape.strokeBorder(highlighted ? Color.white.opacity(0.22) : Color.white.opacity(0.05), lineWidth: highlighted ? 1 : 0.5))
            .animation(Motion.quick, value: highlighted)
    }
}

/// Вкладки-капсула на стекле: выбранная подсвечена «пилюлей», которая переезжает к новой вкладке.
struct Segmented<T: Hashable>: View {
    let items: [(T, String)]
    let selection: T?
    var small = false
    let onSelect: (T) -> Void
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.0) { item in
                let on = item.0 == selection
                Button {
                    Haptics.select()
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { onSelect(item.0) }
                } label: {
                    Text(item.1)
                        .font(.system(size: small ? 13 : 15, weight: on ? .semibold : .regular))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Theme.text : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: small ? 32 : 38)
                        .background {
                            if on { Capsule().fill(Color.white.opacity(0.14)).matchedGeometryEffect(id: "pill", in: pill) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle(hoverScale: 1, pressScale: 0.95))
            }
        }
        .padding(4)
        .glassShape(Capsule())
    }
}

struct Chip: View {
    let text: String
    var ghost = false
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 4)
            .foregroundStyle(ghost ? Theme.muted : Theme.text)
            .background(Color.white.opacity(ghost ? 0.07 : 0.13), in: Capsule())
    }
}

struct Tile: View {
    let title: String
    let value: String
    var unit: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                if let unit { Text(unit).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassPanel(cornerRadius: 18)
    }
}

/// Главное действие экрана — белая капсула.
struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title).font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Theme.onAccent)
                .background(Capsule().fill(Theme.accent).shadow(color: .black.opacity(0.35), radius: 10, y: 4))
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle(hoverScale: 1, pressScale: 0.97))
    }
}

/// Второстепенное действие — стеклянная капсула.
struct SecondaryButton: View {
    let title: String
    var danger = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(danger ? Theme.danger : Theme.text)
                .glassShape(Capsule(), interactive: true)
                .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle(hoverScale: 1, pressScale: 0.97))
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 20, weight: .bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 22).padding(.bottom, 8)
    }
}

/// Крупный заголовок экрана, как в IMusic.
struct ScreenTitle: View {
    let text: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(Theme.muted) }
            Text(text).font(.system(size: 34, weight: .bold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 14)
    }
}

/// Поле для числа: показывает значение из состояния и отдаёт введённое.
struct NumField: View {
    let value: Double?
    let placeholder: String
    let unit: String
    var decimal = true
    var done = false
    let onChange: (Double?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    private func show(_ v: Double?) -> String { v.map(Format.num) ?? "" }
    private func parse(_ s: String) -> Double? { Double(s.replacingOccurrences(of: ",", with: ".")) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        HStack(spacing: 4) {
            TextField(placeholder, text: $text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .focused($focused)
                .font(.system(size: 19, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(done ? Theme.text : Theme.text.opacity(0.92))
            Text(unit).font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(done ? Color.white.opacity(0.14) : Theme.surface2, in: shape)
        .overlay(shape.strokeBorder(focused ? Theme.accent.opacity(0.8) : .clear, lineWidth: 1.2))
        .animation(Motion.quick, value: done)
        .onAppear { text = show(value) }
        .onChange(of: value) { _, v in if !focused { text = show(v) } }
        .onChange(of: text) { _, t in
            let v = parse(t)
            if v != value { onChange(v) }
        }
        .onChange(of: focused) { _, f in if f, !text.isEmpty { DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) } } }
    }
}

/// Тонкая полоса прогресса.
struct ProgressLine: View {
    let fraction: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(Theme.accent).frame(width: fraction > 0 ? max(4, g.size.width * min(fraction, 1)) : 0)
            }
        }
        .frame(height: 4)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: fraction)
    }
}
