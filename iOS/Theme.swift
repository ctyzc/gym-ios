import SwiftUI

enum Theme {
    static let bg = Color(red: 11 / 255, green: 12 / 255, blue: 15 / 255)
    static let surface = Color(red: 21 / 255, green: 23 / 255, blue: 28 / 255)
    static let surface2 = Color(red: 29 / 255, green: 32 / 255, blue: 39 / 255)
    static let line = Color(red: 42 / 255, green: 46 / 255, blue: 55 / 255)
    static let text = Color(red: 238 / 255, green: 240 / 255, blue: 244 / 255)
    static let muted = Color(red: 139 / 255, green: 146 / 255, blue: 161 / 255)
    static let accent = Color(red: 198 / 255, green: 244 / 255, blue: 50 / 255)
    static let accentDim = accent.opacity(0.12)
    static let danger = Color(red: 1, green: 107 / 255, blue: 107 / 255)
}

struct Card<Content: View>: View {
    var highlighted = false
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(highlighted ? Theme.accent.opacity(0.45) : Theme.line))
    }
}

/// Сегментный переключатель в стиле сайта.
struct Segmented<T: Hashable>: View {
    let items: [(T, String)]
    let selection: T?
    var small = false
    let onSelect: (T) -> Void
    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.0) { item in
                let on = item.0 == selection
                Button { onSelect(item.0) } label: {
                    Text(item.1)
                        .font(.system(size: small ? 14 : 15, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: small ? 34 : 40)
                        .foregroundStyle(on ? (small ? Theme.accent : Color.black) : Theme.muted)
                        .background(on ? (small ? Theme.surface2 : Theme.accent) : .clear, in: RoundedRectangle(cornerRadius: small ? 8 : 10))
                        .overlay(RoundedRectangle(cornerRadius: small ? 8 : 10).stroke(on && small ? Theme.line : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: small ? 12 : 14))
        .overlay(RoundedRectangle(cornerRadius: small ? 12 : 14).stroke(Theme.line))
    }
}

struct Chip: View {
    let text: String
    var ghost = false
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold).monospacedDigit())
            .lineLimit(1).fixedSize()
            .padding(.horizontal, 10).padding(.vertical, 3)
            .foregroundStyle(ghost ? Theme.muted : Theme.accent)
            .background(ghost ? Theme.surface2 : Theme.accentDim, in: Capsule())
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
                Text(value).font(.system(size: 20, weight: .heavy).monospacedDigit())
                if let unit { Text(unit).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 17, weight: .heavy))
                .frame(maxWidth: .infinity, minHeight: 54)
                .foregroundStyle(.black)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryButton: View {
    let title: String
    var danger = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(danger ? Theme.danger : Theme.text)
                .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 13, weight: .semibold)).kerning(1).foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 22).padding(.bottom, 8)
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
        HStack(spacing: 4) {
            TextField(placeholder, text: $text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .focused($focused)
                .font(.system(size: 19, weight: .bold).monospacedDigit())
                .foregroundStyle(done ? Theme.accent : Theme.text)
            Text(unit).font(.system(size: 12)).foregroundStyle(Theme.muted).fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(done ? Theme.accentDim : Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(focused ? Theme.accent : .clear))
        .onAppear { text = show(value) }
        .onChange(of: value) { _, v in if !focused { text = show(v) } }
        .onChange(of: text) { _, t in
            let v = parse(t)
            if v != value { onChange(v) }
        }
        .onChange(of: focused) { _, f in if f, !text.isEmpty { DispatchQueue.main.async { UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) } } }
    }
}
