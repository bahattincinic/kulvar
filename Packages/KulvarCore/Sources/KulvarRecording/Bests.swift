import KulvarModel
import KulvarStats

extension Recording {
    /// The best times and powers of a session whose source does not work them out.
    public func bests(sport: Sport, track: Track?) -> [Best] {
        let distances = RecordKind.all.compactMap { kind -> Int? in
            if kind.sport == sport, case .time(let metres) = kind.measure { metres } else { nil }
        }
        var bests = fastestTimes(over: distances).map { Best(.time, $0.key, $0.value) }
        if !power.isEmpty, let track { bests += PowerCurve.bests(of: track).filter { $0.value > 0 }.map { Best(.power, $0.key, $0.value) } }
        return bests
    }
}
