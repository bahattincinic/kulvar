import Foundation

/// What a watch says about an activity beyond the numbers every list shows. Most need a certain watch or sensor, so
/// anything can be missing.
public struct Readings: Equatable, Codable, Sendable {
    /// Steps a minute on foot, turns of the crank on a bike, strokes a minute in water.
    public var cadence: Double?
    public var maxCadence: Double?

    // On foot.
    /// Metres from one step to the next.
    public var strideLength: Double?
    /// Milliseconds.
    public var groundContact: Double?
    /// The left foot's share of the time on the ground.
    public var contactBalance: Double?
    /// Centimetres.
    public var verticalOscillation: Double?
    /// Up and down over forward.
    public var verticalRatio: Double?
    /// The speed that would have cost as much on the flat.
    public var flatSpeed: Double?

    // In water.
    public var swolf: Double?
    public var strokesPerLength: Double?
    /// Metres a stroke.
    public var strokeDistance: Double?
    public var poolLength: Double?

    // On a bike.
    public var stressScore: Double?
    public var intensity: Double?

    public var maxPower: Double?
    /// From 0 to 5.
    public var aerobicEffect: Double?
    public var anaerobicEffect: Double?
    /// A word for what the session was good for, such as "TEMPO".
    public var benefit: String?
    /// Breaths a minute.
    public var respiration: Double?
    /// Degrees Celsius.
    public var temperature: ClosedRange<Double>?
    public var sets: Int?
    public var repetitions: Int?

    public init() {}

    public var hasRunningForm: Bool {
        [cadence, strideLength, groundContact, contactBalance, verticalOscillation, verticalRatio].contains { $0 != nil }
    }

    /// Works out what the list left out from the recording.
    public mutating func fill(from track: Track, sport: Sport) {
        func mean(_ value: KeyPath<Track.Sample, Double?>) -> Double? {
            let known = track.samples.compactMap { $0[keyPath: value] }.filter { $0 > 0 }
            return known.isEmpty ? nil : known.reduce(0, +) / Double(known.count)
        }
        switch sport {
        case .run, .walk:
            cadence = cadence ?? mean(\.cadence).map { $0 * 2 }
            strideLength = strideLength ?? mean(\.strideLength)
            groundContact = groundContact ?? mean(\.groundContact)
            contactBalance = contactBalance ?? mean(\.contactBalance)
            verticalOscillation = verticalOscillation ?? mean(\.verticalOscillation)
            verticalRatio = verticalRatio ?? mean(\.verticalRatio)
        case .ride: cadence = cadence ?? mean(\.cadence)
        default: break
        }
        maxPower = maxPower ?? track.samples.compactMap(\.power).max()
    }
}
