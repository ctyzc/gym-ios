import Foundation
import HealthKit
import Observation
import WatchKit

/// Силовая тренировка в HealthKit: держит приложение активным при опущенной руке,
/// показывает пульс и записывает тренировку в «Здоровье».
@MainActor
@Observable
final class WorkoutManager: NSObject {
    static let shared = WorkoutManager()
    private let health = HKHealthStore()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private(set) var heartRate: Double?
    var running: Bool { session != nil }

    static var configuration: HKWorkoutConfiguration {
        let c = HKWorkoutConfiguration()
        c.activityType = .traditionalStrengthTraining
        c.locationType = .indoor
        return c
    }

    func requestAuthorization() async {
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let share: Set = [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        try? await health.requestAuthorization(toShare: share, read: read)
    }

    func start() {
        guard session == nil else { return }
        do {
            let s = try HKWorkoutSession(healthStore: health, configuration: Self.configuration)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: health, workoutConfiguration: Self.configuration)
            s.delegate = self
            b.delegate = self
            session = s
            builder = b
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
        } catch {
            session = nil
            builder = nil
        }
    }

    /// Заканчивает тренировку; save = записать в «Здоровье».
    func end(save: Bool) {
        guard let s = session, let b = builder else { return }
        session = nil
        builder = nil
        heartRate = nil
        s.end()
        b.endCollection(withEnd: Date()) { _, _ in
            if save { b.finishWorkout { _, _ in } } else { b.discardWorkout() }
        }
    }
}

extension WorkoutManager: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(_ s: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ s: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.session = nil; self.builder = nil }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ b: HKLiveWorkoutBuilder) {}
    nonisolated func workoutBuilder(_ b: HKLiveWorkoutBuilder, didCollectDataOf types: Set<HKSampleType>) {
        let hr = HKQuantityType(.heartRate)
        guard types.contains(hr), let q = b.statistics(for: hr)?.mostRecentQuantity() else { return }
        let bpm = q.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        Task { @MainActor in self.heartRate = bpm }
    }
}

/// Вибрация в конце отдыха. Пока идёт тренировка в HealthKit, срабатывает и при опущенной руке.
@MainActor
enum RestHaptics {
    private static var timer: Timer?
    private static var scheduledFor: Date?

    static func update(_ end: Date?) {
        guard end != scheduledFor else { return }
        timer?.invalidate()
        scheduledFor = end
        guard let end, end > .now else { return }
        timer = Timer.scheduledTimer(withTimeInterval: end.timeIntervalSinceNow, repeats: false) { _ in
            Task { @MainActor in
                WKInterfaceDevice.current().play(.notification)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { WKInterfaceDevice.current().play(.notification) }
                scheduledFor = nil
            }
        }
    }
}
