import SwiftUI

/// Шторка с техникой: большое фото (кадры «исходное положение» и «движение» сменяют друг друга),
/// шаги, заметка из программы и варианты замены.
struct ExerciseSheet: View {
    let gallery: [ExerciseMedia]
    let title: String
    var prescription: String? = nil
    var note: String = ""
    @State private var selected: ExerciseMedia?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let media = selected ?? gallery.first
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let media {
                    FramePlayer(media: media).id(media.id)
                    Text(media.name).font(.system(size: 26, weight: .bold)).padding(.top, 18)
                    Text(media.gear).font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 2)
                } else {
                    Text(title).font(.system(size: 26, weight: .bold)).padding(.top, 8)
                }
                if let prescription {
                    Chip(text: prescription).padding(.top, 12)
                }
                if let media {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(media.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(i + 1)").font(.system(size: 13, weight: .bold, design: .rounded))
                                    .frame(width: 24, height: 24)
                                    .foregroundStyle(Theme.onAccent)
                                    .background(Circle().fill(Theme.accent.opacity(0.9)))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.title).font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                                    Text(step.text).font(.body)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassPanel(cornerRadius: 20)
                    .padding(.top, 16)
                }
                if !note.isEmpty {
                    Text(note).font(.subheadline).foregroundStyle(Theme.muted).padding(.top, 14)
                }
                if gallery.count > 1 {
                    Text(gallery.first?.slug == ExerciseLibrary.warmup.first?.slug ? "Варианты разминки" : "Варианты и замены")
                        .font(.system(size: 20, weight: .bold)).padding(.top, 24).padding(.bottom, 10)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(gallery) { m in
                                let on = m == media
                                Button {
                                    Haptics.select()
                                    withAnimation(Motion.page) { selected = m }
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ExerciseThumb(media: m, size: 96, radius: 14)
                                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(on ? Theme.accent : .clear, lineWidth: 2))
                                        Text(m.name).font(.caption.weight(on ? .semibold : .regular))
                                            .foregroundStyle(on ? Theme.text : Theme.muted)
                                            .lineLimit(2).multilineTextAlignment(.leading)
                                            .frame(width: 96, alignment: .leading)
                                    }
                                }
                                .buttonStyle(PressableStyle(pressScale: 0.95))
                            }
                        }
                    }
                    .scrollClipDisabled()
                }
                if let media {
                    Text(media.credit).font(.caption2).foregroundStyle(Theme.muted.opacity(0.7)).padding(.top, 22)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 30)
        }
        .foregroundStyle(Theme.text)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.regularMaterial)
    }
}

/// Фото 4:3: кадры сменяются плавным растворением, нажатие переключает вручную.
/// При «Уменьшении движения» кадры не листаются сами.
struct FramePlayer: View {
    let media: ExerciseMedia
    @State private var frame = 0
    @State private var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        let frames = media.frames
        ZStack(alignment: .bottomLeading) {
            ZStack {
                ForEach(Array(frames.enumerated()), id: \.offset) { i, name in
                    Image(name).resizable().scaledToFill()
                        .opacity(i == frame ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(4 / 3, contentMode: .fit)
            .clipped()
            // подпись текущего кадра на мягком затемнении
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            HStack(spacing: 8) {
                Text(media.steps[safe: frame]?.title ?? "")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .contentTransition(.opacity)
                Spacer()
                if frames.count > 1 {
                    HStack(spacing: 5) {
                        ForEach(frames.indices, id: \.self) { i in
                            Capsule().fill(.white.opacity(i == frame ? 0.95 : 0.4))
                                .frame(width: i == frame ? 16 : 6, height: 6)
                        }
                    }
                }
            }
            .padding(14)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
        .contentShape(shape)
        .onTapGesture {
            guard frames.count > 1 else { return }
            Haptics.select()
            paused = true
            withAnimation(.easeInOut(duration: 0.35)) { frame = (frame + 1) % frames.count }
        }
        .task(id: paused) {
            guard frames.count > 1, !reduceMotion else { return }
            // после ручного нажатия ждём подольше, потом снова листаем сами
            if paused { try? await Task.sleep(for: .seconds(4)); paused = false; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.4))
                if Task.isCancelled { break }
                withAnimation(.easeInOut(duration: 0.6)) { frame = (frame + 1) % frames.count }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: frame)
    }
}
