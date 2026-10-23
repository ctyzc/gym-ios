import ActivityKit
import AudioToolbox
import Foundation
import UIKit
import UserNotifications

/// Live Activity тренировки: держит её в соответствии с текущим черновиком.
@MainActor
enum LiveActivity {
    static func state(_ store: Store, _ dayId: String) -> WorkoutAttributes.ContentState? {
        let p = store.progress(dayId)
        guard let started = store.started(dayId) ?? (p.done > 0 ? nowMs() : nil) else { return nil }
        let draft = store.data.draft[dayId]
        let restEnd = store.restEnd(dayId)
        let restStart = restEnd.flatMap { e in draft?.restTotal.map { e.addingTimeInterval(-Double($0)) } }
        var exercise = "Все подходы сделаны"
        var detail = "Нажмите «Завершить тренировку»"
        var setLabel = "", unit = "кг"
        var weight: Double?, reps: Int?
        if let (ex, i) = store.nextUp(dayId) {
            let e = store.entry(dayId, ex)
            exercise = ex.name
            let target = store.data.targetReps(ex, e, i)
            var parts = ["Подход \(i + 1) из \(e.sets.count)"]
            let w = e.sets[i].w
            if ex.kind != .body, let w { parts.append("\(Format.num(w)) \(Format.unit(ex.kind, e.equipment))" + (target.map { " × \($0)" } ?? "")) }
            else if let target { parts.append("\(target) повт.") }
            detail = parts.joined(separator: " · ")
            setLabel = "Подход \(i + 1) из \(e.sets.count)"
            unit = Format.unit(ex.kind, e.equipment)
            weight = ex.kind == .body ? nil : (w ?? 0)
            reps = e.sets[i].r ?? target
        }
        return .init(startedAt: Date(timeIntervalSince1970: Double(started) / 1000), restStart: restStart, restEnd: restEnd,
                     exercise: exercise, detail: detail, done: p.done, total: p.total,
                     setLabel: setLabel, weight: weight, unit: unit, reps: reps)
    }

    static func update(_ store: Store, _ dayId: String) {
        let current = Activity<WorkoutAttributes>.activities
        guard let st = state(store, dayId) else {
            for a in current where a.attributes.dayId == dayId { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let content = ActivityContent(state: st, staleDate: nil)
        if let a = current.first(where: { $0.attributes.dayId == dayId }) {
            Task { await a.update(content) }
        } else {
            // одна тренировка за раз
            for a in current { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            _ = try? Activity.request(attributes: WorkoutAttributes(dayId: dayId, dayName: store.day(dayId).name), content: content)
        }
    }

    /// Тренировку начали на часах, а Live Activity из фона iOS включить не даёт —
    /// предлагаем открыть приложение уведомлением (один раз на тренировку).
    private static var notifiedStart: Millis?
    static func remindToOpen(_ store: Store, _ dayId: String) {
        guard let started = store.started(dayId), notifiedStart != started,
              UIApplication.shared.applicationState != .active,
              !Activity<WorkoutAttributes>.activities.contains(where: { $0.attributes.dayId == dayId }) else { return }
        notifiedStart = started
        let c = UNMutableNotificationContent()
        c.title = "Тренировка идёт"
        c.body = "\(store.day(dayId).name) начата на часах. Откройте Gym, чтобы таймеры появились на Dynamic Island."
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "remote-start", content: c, trigger: nil))
    }

    static func endAll() {
        for a in Activity<WorkoutAttributes>.activities { Task { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}

/// Уведомление об окончании отдыха — придёт и на часы, если iPhone заблокирован.
@MainActor
enum RestAlert {
    static let id = "rest-end"
    private static var tick: Timer?

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func update(_ store: Store, _ dayId: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        tick?.invalidate()
        guard let end = store.restEnd(dayId) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Отдых окончен"
        if let (ex, i) = store.nextUp(dayId) { content.body = "\(ex.name) · подход \(i + 1)" }
        if store.soundOn { content.sound = .default }
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        // если приложение открыто — вибрация и звук прямо в нём
        tick = Timer.scheduledTimer(withTimeInterval: end.timeIntervalSinceNow, repeats: false) { _ in
            Task { @MainActor in
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if store.soundOn { AudioServicesPlaySystemSound(1013) }
                LiveActivity.update(store, dayId)
            }
        }
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}

import HealthKit

/// «Начать тренировку» на iPhone сразу открывает тренировку на часах.
enum PhoneWatch {
    private static let health = HKHealthStore()
    static func launch() {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let c = HKWorkoutConfiguration()
        c.activityType = .traditionalStrengthTraining
        c.locationType = .indoor
        health.startWatchApp(with: c) { _, _ in }
    }
}
