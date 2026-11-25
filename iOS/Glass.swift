import Observation
import SwiftUI

// Стекло, кнопки, анимации и живой фон — перенесены из IMusic (Sources/Shared/Glass.swift, Theme.swift).

/// Liquid Glass с запасным вариантом: на системах до iOS 26 — обычный полупрозрачный материал.
extension View {
    /// Стеклянная панель со скруглением. `legibility` — насколько подкрасить стекло цветом фона,
    /// чтобы текст читался поверх пёстрого фона (0 — чистое стекло).
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat = Theme.radius, legibility: Double = 0.2, interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(iOS 26, *) {
            let glass = Glass.regular.tint(Theme.bg.opacity(legibility))
            self.glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }

    /// Стекло произвольной формы (круг, капсула).
    @ViewBuilder
    func glassShape(_ shape: some Shape, legibility: Double = 0.2, interactive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            let glass = Glass.regular.tint(Theme.bg.opacity(legibility))
            self.glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }

    func appearStagger(_ index: Int) -> some View { modifier(AppearStagger(index: index)) }
}

/// Общие параметры анимаций. При «Уменьшении движения» сдвиги заменяются растворением.
enum Motion {
    static var reduce: Bool { UIAccessibility.isReduceMotionEnabled }
    static let quick = Animation.spring(response: 0.3, dampingFraction: 0.75)
    static let page = Animation.spring(response: 0.38, dampingFraction: 0.88)
    static let bar = Animation.spring(response: 0.42, dampingFraction: 0.86)
}

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func thud() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

/// Кнопка без подложки: при нажатии сжимается и чуть темнеет.
struct PressableStyle: ButtonStyle {
    var hoverScale: CGFloat = 1
    var pressScale: CGFloat = 0.93

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .brightness(configuration.isPressed ? -0.08 : 0)
            .scaleEffect(configuration.isPressed ? pressScale : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// Кнопка-значок в кружке-стекле.
struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 36
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.text.opacity(0.85))
            .frame(width: size, height: size)
            .background(Circle().fill(Color.white.opacity(configuration.isPressed ? 0.18 : 0.08)))
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// Карточки появляются по очереди.
struct AppearStagger: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || Motion.reduce ? 0 : 10)
            .onAppear {
                guard !shown else { return }
                let delay = index < 20 ? Double(index) * 0.03 : 0
                withAnimation(.easeOut(duration: 0.32).delay(delay)) { shown = true }
            }
    }
}

// MARK: - Живой фон

/// Тона фото текущего упражнения (холодные серо-голубые, от тёмного к светлому) — из них собирается фон.
@MainActor
@Observable
final class ThemeStore {
    static let shared = ThemeStore()
    private(set) var palette: [Color] = []
    /// Идёт тренировка — фон медленно переливается.
    var moving = false
    @ObservationIgnored private var current: String?

    func setCover(_ name: String?) {
        guard name != current else { return }
        current = name
        let tones = name.flatMap { UIImage(named: $0) }.map(Self.tones) ?? []
        withAnimation(.easeInOut(duration: 1.4)) { palette = tones }
    }

    /// Яркость каждой четверти фото, переведённая в холодный серый: цвет фото в интерфейс не попадает.
    nonisolated static func tones(of image: UIImage) -> [Color] {
        luminances(of: image).map { Color(hue: 0.62, saturation: 0.22, brightness: 0.30 + 0.55 * $0) }
    }

    nonisolated static func luminances(of image: UIImage) -> [Double] {
        let side = 24
        guard let cg = image.cgImage,
              let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = ctx.data else { return [] }
        let px = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        let half = side / 2
        return [(0, 0), (half, 0), (0, half), (half, half)].map { ox, oy in
            var sum = 0.0
            for y in oy..<(oy + half) {
                for x in ox..<(ox + half) {
                    let i = (y * side + x) * 4
                    sum += 0.2126 * Double(px[i]) + 0.7152 * Double(px[i + 1]) + 0.0722 * Double(px[i + 2])
                }
            }
            return sum / Double(half * half) / 255
        }
    }
}

/// Фон экрана: тёмный тон и мягкое свечение по яркости фото текущего упражнения.
struct ThemedBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var strength = 0.22

    var body: some View {
        let theme = ThemeStore.shared
        ZStack {
            Theme.bg
            if !theme.palette.isEmpty {
                LiveMesh(colors: theme.palette, base: Theme.bg, strength: strength, moving: theme.moving && !reduceMotion)
            } else {
                RadialGradient(colors: [Color.white.opacity(0.055), .clear], center: .top, startRadius: 0, endRadius: 720)
            }
        }
        .ignoresSafeArea()
    }
}

private struct LiveMesh: View {
    let colors: [Color]
    let base: Color
    let strength: Double
    let moving: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !moving)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            MeshGradient(width: 3, height: 3, points: points(at: t), colors: meshColors)
        }
        .animation(.easeInOut(duration: 1.4), value: colors)
    }

    /// Девять цветов сетки: тона фото, приглушённые фоном; углы спокойнее середины.
    private var meshColors: [Color] {
        let order = [0, 1, 2, 3, 0, 1, 2, 3, 0]
        let corners: Set<Int> = [0, 2, 6, 8]
        return order.enumerated().map { index, pick in
            let amount = corners.contains(index) ? strength * 0.55 : strength
            return base.mix(with: colors[pick % colors.count], by: amount)
        }
    }

    /// Узлы сетки медленно дрейфуют; точки на краях двигаются только вдоль своего края.
    private func points(at t: Double) -> [SIMD2<Float>] {
        func drift(_ phase: Double, _ speed: Double) -> Float { Float(sin(t * speed + phase) * 0.09) }
        return [
            [0, 0], [0.5 + drift(0.0, 0.21), 0], [1, 0],
            [0, 0.5 + drift(1.3, 0.17)], [0.5 + drift(2.1, 0.23), 0.5 + drift(4.2, 0.19)], [1, 0.5 + drift(3.4, 0.15)],
            [0, 1], [0.5 + drift(5.0, 0.18), 1], [1, 1],
        ]
    }
}
