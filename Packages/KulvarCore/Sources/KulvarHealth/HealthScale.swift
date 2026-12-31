#if os(iOS)
    import Foundation
    import HealthKit
    import KulvarModel

    /// Body weight in Apple Health, whichever source the training comes from. The only thing Kulvar ever writes there,
    /// and only once that was turned on.
    public struct HealthScale: Sendable {
        private let store = HKHealthStore()
        private static let type = HKQuantityType(.bodyMass)
        /// Marks Kulvar's own entries by their day, so that a corrected one takes the place of the one before.
        private static func identifier(_ day: Date) -> String { "kulvar-weight-\(Calendar.trainingDay(day))" }

        public init() {}

        public static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

        public func requestAccess() async throws { try await store.requestAuthorization(toShare: [Self.type], read: [Self.type]) }

        /// Whether writing was allowed. About reading iOS says nothing.
        public var canWrite: Bool { store.authorizationStatus(for: Self.type) == .sharingAuthorized }

        /// The last weight of every day that another app or scale entered.
        public func weights(since first: Date) async throws -> [BodyWeight] {
            let start = first.addingTimeInterval(-TimeInterval(TimeZone.current.secondsFromGMT(for: first)))
            let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
                HKQuery.predicateForSamples(withStart: start, end: nil),
                NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: [HKSource.default()])),
            ])
            do {
                let samples = try await HKSampleQueryDescriptor(
                    predicates: [.quantitySample(type: Self.type, predicate: predicate)], sortDescriptors: [SortDescriptor(\.startDate)]
                ).result(for: store)
                var weights: [Date: BodyWeight] = [:]
                for sample in samples {
                    let day = Calendar.training.startOfDay(for: Calendar.trainingNow(sample.startDate))
                    weights[day] = BodyWeight(day: day, kilograms: sample.quantity.doubleValue(for: .gramUnit(with: .kilo)))
                }
                return weights.values.sorted { $0.day < $1.day }
            } catch let error as HKError where error.code == .errorDatabaseInaccessible {
                throw HealthLocked()
            }
        }

        public func save(_ weight: BodyWeight) async throws {
            guard canWrite else { return }
            let noon = weight.day.addingTimeInterval(12 * 3600)
            let time = min(noon.addingTimeInterval(-TimeInterval(TimeZone.current.secondsFromGMT(for: noon))), .now)
            let sample = HKQuantitySample(
                type: Self.type, quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: weight.kilograms), start: time, end: time,
                metadata: [
                    HKMetadataKeySyncIdentifier: Self.identifier(weight.day),
                    HKMetadataKeySyncVersion: Int(Date.now.timeIntervalSince1970), HKMetadataKeyWasUserEntered: true,
                ])
            try await store.save(sample)
        }

        /// Takes back what Kulvar wrote for a day.
        public func delete(_ day: Date) async throws {
            guard canWrite else { return }
            let predicate = HKQuery.predicateForObjects(
                withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [Self.identifier(day)])
            try await store.deleteObjects(of: Self.type, predicate: predicate)
        }
    }
#endif
