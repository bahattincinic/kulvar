import KulvarHealth
import KulvarModel
import KulvarStats

extension HealthRecording {
    /// The best times and powers of a session that Garmin has not worked out. They go under the names Garmin uses, so
    /// records and the power curve find them in the same place.
    func garminBests(sport: Sport, track: Track?) -> [String: Double] {
        var bests: [String: Double] = [:]
        let distances = RecordKind.all.compactMap { kind -> Int? in
            if kind.sport == sport, case .time(let metres) = kind.measure { metres } else { nil }
        }
        for (metres, seconds) in fastestTimes(over: distances) {
            bests[RecordKind(sport, .time(over: metres)).garminField!] = seconds
        }
        if !power.isEmpty, let track {
            for (seconds, power) in PowerCurve.bests(of: track) where power > 0 {
                bests[RecordKind(sport, .power(for: seconds)).garminField!] = power
            }
        }
        return bests
    }
}
