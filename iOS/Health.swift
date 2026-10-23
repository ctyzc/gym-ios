import Foundation
import HealthKit

/// «Здоровье» на iPhone: запись тренировок, сделанных без часов, и вес тела в истории.
@MainActor
enum PhoneHealth {
    private static let store = HKHealthStore()
    private static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    static func requestAuthorization() async {
        guard available else { return }
        try? await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [HKQuantityType(.bodyMass)])
    }

    /// Силовая тренировка в «Здоровье». Не вызывается, если её уже пишут часы.
    static func saveWorkout(start: Date, end: Date) {
        guard available, end > start else { return }
        let c = HKWorkoutConfiguration()
        c.activityType = .traditionalStrengthTraining
        c.locationType = .indoor
        let b = HKWorkoutBuilder(healthStore: store, configuration: c, device: .local())
        b.beginCollection(withStart: start) { ok, _ in
            guard ok else { return }
            b.endCollection(withEnd: end) { _, _ in b.finishWorkout { _, _ in } }
        }
    }

    /// Последний вес тела не позже указанной даты (кг).
    static func bodyWeight(before date: Date = .now) async -> Double? {
        guard available else { return nil }
        let type = HKQuantityType(.bodyMass)
        let pred = HKQuery.predicateForSamples(withStart: nil, end: date)
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: pred, limit: 1,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)]) { _, samples, _ in
                let kg = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: .gramUnit(with: .kilo))
                cont.resume(returning: kg)
            }
            store.execute(q)
        }
    }

    /// Проставляет вес тела недавним тренировкам, у которых его ещё нет (в том числе пришедшим с часов).
    static func fillBodyWeight(_ s: Store) async {
        let recent = s.data.sessions.filter { $0.bodyWeight == nil && $0.dateValue > Date().addingTimeInterval(-2 * 86400) }
        for var x in recent {
            guard let w = await bodyWeight(before: x.dateValue.addingTimeInterval(3600)) else { return }
            x.bodyWeight = (w * 10).rounded() / 10
            s.updateSession(x)
        }
    }
}
