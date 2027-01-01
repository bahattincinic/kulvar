#if os(iOS)
    import CoreLocation
    import Foundation
    import HealthKit
    import KulvarModel
    import KulvarRecording

    /// Reads workouts and days from Apple Health. Only `HealthScale` writes to it.
    public struct HealthKitReader: HealthReader {
        private let store = HKHealthStore()

        public init() {}

        public static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

        private static let distances: [HKQuantityTypeIdentifier] = [
            .distanceWalkingRunning, .distanceCycling, .distanceSwimming, .distanceWheelchair, .distanceRowing,
            .distancePaddleSports, .distanceCrossCountrySkiing, .distanceSkatingSports, .distanceDownhillSnowSports,
        ]
        private static let powers: [HKQuantityTypeIdentifier] = [.cyclingPower, .runningPower]
        private static let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

        public func requestAccess() async throws {
            let quantities = Self.distances + Self.powers + [.heartRate, .activeEnergyBurned, .swimmingStrokeCount]
            var types = Set<HKObjectType>(quantities.map { HKQuantityType($0) })
            types.formUnion([.workoutType(), HKSeriesType.workoutRoute(), HKCharacteristicType(.dateOfBirth)])
            try await store.requestAuthorization(toShare: [], read: types)
        }

        public func workouts(startingIn range: ClosedRange<Date>?) async throws -> [HealthWorkout] {
            let predicate = range.map {
                HKQuery.predicateForSamples(withStart: $0.lowerBound, end: $0.upperBound, options: .strictStartDate)
            }
            return try await unlocked {
                try await HKSampleQueryDescriptor(
                    predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
                ).result(for: store).map(Self.workout)
            }
        }

        public func recording(of workout: HealthWorkout) async throws -> Recording {
            try await unlocked {
                let found = try await HKSampleQueryDescriptor(
                    predicates: [.workout(HKQuery.predicateForObject(with: workout.id))], sortDescriptors: [], limit: 1
                ).result(for: store)
                guard let source = found.first else { return Recording() }
                let own = HKQuery.predicateForObjects(from: source)
                // Many apps save heart rate next to the workout and not in it. Anything else measured at the same time
                // may be the phone counting along with the watch.
                let during = HKQuery.predicateForSamples(
                    withStart: source.startDate, end: source.endDate, options: .strictStartDate)

                let strokes = source.isPoolSwim ? try await stretches([.swimmingStrokeCount], .count(), own) : []
                return try await Recording(
                    places: places(own), heartRate: readings([.heartRate], Self.beatsPerMinute, during),
                    power: readings(Self.powers, .watt(), own), stretches: stretches(Self.distances, .meter(), own),
                    lengths: Self.lengths(of: source, strokes: strokes))
            }
        }

        public func dateOfBirth() async throws -> Date? {
            // Throws when it is not filled in, which is not a problem.
            guard let components = try? store.dateOfBirthComponents() else { return nil }
            return Calendar(identifier: .gregorian).date(from: components)
        }

        // MARK: - Days

        public func requestDays(_ measures: Set<RecoveryMeasure>) async throws {
            let types = measures.map { measure -> HKObjectType in
                switch measure {
                case .sleep: HKCategoryType(.sleepAnalysis)
                case .variability: HKQuantityType(.heartRateVariabilitySDNN)
                case .restingHeartRate: HKQuantityType(.restingHeartRate)
                case .steps: HKQuantityType(.stepCount)
                }
            }
            try await store.requestAuthorization(toShare: [], read: Set(types))
        }

        /// In the time zone the iPhone is in now. Days spent in another one are cut a little differently.
        public func days(in range: ClosedRange<Date>, _ measures: Set<RecoveryMeasure>) async throws -> [DailyHealth] {
            let zone = TimeZone.current
            // From wall-clock time to real time.
            func real(_ day: Date) -> Date { day.addingTimeInterval(-TimeInterval(zone.secondsFromGMT(for: day))) }
            let (start, end) = (real(range.lowerBound), real(range.upperBound.addingTimeInterval(86_400)))
            return try await unlocked {
                // Asking for what was never requested is an error.
                async let steps = measures.contains(.steps) ? values(.stepCount, .count(), .cumulativeSum, start, end) : [:]
                async let resting =
                    measures.contains(.restingHeartRate)
                    ? values(.restingHeartRate, Self.beatsPerMinute, .discreteAverage, start, end) : [:]
                async let variability =
                    measures.contains(.variability)
                    ? values(.heartRateVariabilitySDNN, .secondUnit(with: .milli), .discreteAverage, start, end) : [:]
                async let nights = measures.contains(.sleep) ? nights(from: start, to: end, zone) : []
                var days = Dictionary(try await nights.map { ($0.day, $0) }) { first, _ in first }
                func add(_ values: [Date: Double], _ path: WritableKeyPath<DailyHealth, Double?>) {
                    for (day, value) in values where value > 0 { days[day, default: DailyHealth(day: day)][keyPath: path] = value }
                }
                add(try await steps, \.steps)
                add(try await resting, \.restingHeartRate)
                add(try await variability, \.variability)
                return days.values.sorted { $0.day < $1.day }
            }
        }

        /// One value for each day. Health takes care of steps that a phone and a watch both counted.
        private func values(
            _ type: HKQuantityTypeIdentifier, _ unit: HKUnit, _ options: HKStatisticsOptions, _ start: Date, _ end: Date
        ) async throws -> [Date: Double] {
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
            let collection = try await HKStatisticsCollectionQueryDescriptor(
                predicate: .quantitySample(type: HKQuantityType(type), predicate: predicate), options: options,
                anchorDate: Calendar.current.startOfDay(for: start), intervalComponents: DateComponents(day: 1)
            ).result(for: store)
            var values: [Date: Double] = [:]
            for statistics in collection.statistics() {
                let quantity = options == .cumulativeSum ? statistics.sumQuantity() : statistics.averageQuantity()
                let day = Calendar.training.startOfDay(for: Calendar.trainingNow(statistics.startDate))
                values[day] = quantity?.doubleValue(for: unit)
            }
            return values
        }

        private func nights(from start: Date, to end: Date, _ zone: TimeZone) async throws -> [DailyHealth] {
            // The first night begins on the evening before.
            let predicate = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-86_400), end: end)
            let samples = try await HKSampleQueryDescriptor(
                predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: store)
            let stretches = samples.compactMap { sample -> SleepStretch? in
                let phase: SleepStretch.Phase
                switch HKCategoryValueSleepAnalysis(rawValue: sample.value) {
                case .asleepDeep: phase = .deep
                case .asleepCore: phase = .light
                case .asleepREM: phase = .rem
                case .asleepUnspecified: phase = .unknown
                default: return nil
                }
                return SleepStretch(
                    start: sample.startDate, end: sample.endDate, phase: phase, source: sample.sourceRevision.source.bundleIdentifier)
            }
            let first = Calendar.training.startOfDay(for: Calendar.trainingNow(start, in: zone))
            return SleepStretch.nights(stretches, in: zone).filter { $0.day >= first }
        }

        // MARK: - Queries

        private func unlocked<Value>(_ query: () async throws -> Value) async throws -> Value {
            do { return try await query() } catch let error as HKError where error.code == .errorDatabaseInaccessible {
                throw HealthLocked()
            }
        }

        private func places(_ predicate: NSPredicate) async throws -> [Recording.Place] {
            let routes = try await HKSampleQueryDescriptor(
                predicates: [.workoutRoute(predicate)], sortDescriptors: [SortDescriptor(\.startDate)]
            ).result(for: store)
            var places: [Recording.Place] = []
            for route in routes {
                for try await location in HKWorkoutRouteQueryDescriptor(route).results(for: store)
                where location.horizontalAccuracy >= 0 {
                    places.append(
                        .init(
                            time: location.timestamp, latitude: location.coordinate.latitude,
                            longitude: location.coordinate.longitude,
                            altitude: location.verticalAccuracy >= 0 ? location.altitude : nil,
                            speed: location.speed >= 0 ? location.speed : nil))
                }
            }
            return places.sorted { $0.time < $1.time }
        }

        private func readings(
            _ types: [HKQuantityTypeIdentifier], _ unit: HKUnit, _ predicate: NSPredicate
        ) async throws -> [Recording.Reading] {
            try await stretches(types, unit, predicate).map { .init(time: $0.start, value: $0.distance) }
        }

        /// Older readings are stored many to a sample, so a plain query would only see their averages.
        private func stretches(
            _ types: [HKQuantityTypeIdentifier], _ unit: HKUnit, _ predicate: NSPredicate
        ) async throws -> [Recording.Stretch] {
            var found: [Recording.Stretch] = []
            for type in types {
                let query = HKQuantitySeriesSampleQueryDescriptor(
                    predicate: .quantitySample(type: HKQuantityType(type), predicate: predicate),
                    options: .orderByQuantitySampleStartDate)
                for try await result in query.results(for: store) {
                    found.append(
                        .init(
                            start: result.dateInterval.start, end: result.dateInterval.end,
                            distance: result.quantity.doubleValue(for: unit)))
                }
            }
            return found.sorted { $0.start < $1.start }
        }

        // MARK: - Translation

        private static func workout(_ workout: HKWorkout) -> HealthWorkout {
            let metadata = workout.metadata ?? [:]
            let zone = (metadata[HKMetadataKeyTimeZone] as? String).flatMap { TimeZone(identifier: $0) } ?? .current
            let heartRate = workout.statistics(for: HKQuantityType(.heartRate))
            return HealthWorkout(
                id: workout.uuid, typeKey: typeKey(of: workout), start: workout.startDate, end: workout.endDate,
                duration: workout.duration, secondsFromGMT: zone.secondsFromGMT(for: workout.startDate),
                distance: distances.reduce(0) {
                    $0 + (workout.statistics(for: HKQuantityType($1))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0)
                },
                climb: (metadata[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()),
                calories: workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
                    .doubleValue(for: .kilocalorie()),
                averageHeartRate: heartRate?.averageQuantity()?.doubleValue(for: beatsPerMinute),
                maxHeartRate: heartRate?.maximumQuantity()?.doubleValue(for: beatsPerMinute),
                averagePower: powers.lazy.compactMap {
                    workout.statistics(for: HKQuantityType($0))?.averageQuantity()?.doubleValue(for: .watt())
                }.first,
                isManual: metadata[HKMetadataKeyWasUserEntered] as? Bool ?? false)
        }

        /// A watch marks every length of a pool as a lap.
        private static func lengths(
            of workout: HKWorkout, strokes: [Recording.Stretch]
        ) -> [Track.PoolLength] {
            guard workout.isPoolSwim else { return [] }
            return (workout.workoutEvents ?? []).filter { $0.type == .lap && $0.dateInterval.duration > 0 }.map { event in
                let count = strokes.filter { $0.start >= event.dateInterval.start && $0.start < event.dateInterval.end }
                    .reduce(0) { $0 + $1.distance }
                return Track.PoolLength(
                    start: event.dateInterval.start, duration: event.dateInterval.duration,
                    strokes: count > 0 ? Int(count.rounded()) : nil)
            }.sorted { $0.start < $1.start }
        }

        private static func typeKey(of workout: HKWorkout) -> String {
            let isIndoor = workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool ?? false
            return switch workout.workoutActivityType {
            case .running: isIndoor ? "treadmill_running" : "running"
            case .wheelchairRunPace: "wheelchair_running"
            case .cycling: isIndoor ? "indoor_cycling" : "cycling"
            case .handCycling: "hand_cycling"
            case .swimming: workout.isPoolSwim ? "lap_swimming" : "open_water_swimming"
            case .swimBikeRun: "multi_sport"
            case .traditionalStrengthTraining, .functionalStrengthTraining: "strength_training"
            case .walking, .wheelchairWalkPace: "walking"
            case .hiking: "hiking"
            case .yoga: "yoga"
            case .pilates: "pilates"
            case .coreTraining: "core_training"
            case .highIntensityIntervalTraining: "hiit"
            case .rowing: "rowing"
            case .elliptical: "elliptical"
            case .stairClimbing, .stairs, .stepTraining: "stair_climbing"
            case .crossCountrySkiing: "cross_country_skiing"
            case .downhillSkiing: "downhill_skiing"
            case .snowboarding: "snowboarding"
            case .soccer: "soccer"
            case .basketball: "basketball"
            case .tennis: "tennis"
            case .cardioDance, .socialDance: "dance"
            default: "other"
            }
        }
    }

    extension HKWorkout {
        fileprivate var isPoolSwim: Bool {
            guard workoutActivityType == .swimming else { return false }
            let place = metadata?[HKMetadataKeySwimmingLocationType] as? Int
            return place.flatMap { HKWorkoutSwimmingLocationType(rawValue: $0) } == .pool || metadata?[HKMetadataKeyLapLength] != nil
        }
    }
#endif
