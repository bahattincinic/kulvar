import Foundation
import KulvarModel
import KulvarStats

/// The language of the views. What the model reads is always English with fixed units.
public enum ViewLanguage: String, Sendable { case en, tr }

struct Words: Sendable {
    var language: ViewLanguage

    func callAsFunction(_ english: String, _ turkish: String) -> String { language == .tr ? turkish : english }

    var locale: Locale { Locale(identifier: language == .tr ? "tr_TR" : "en_GB") }

    func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    func signed(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)).locale(locale))
    }

    func percent(_ share: Double) -> String {
        share.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    func duration(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        let (hour, minute) = (self("h", " sa"), self("m", " dk"))
        return minutes < 60 ? "\(minutes)\(minute)" : "\(minutes / 60)\(hour) \(String(format: "%02d", minutes % 60))\(minute)"
    }

    func value(_ value: Double, of metric: Metric) -> String {
        switch metric {
        case .distance: "\(number(value / 1000, digits: value < 100_000 ? 1 : 0)) km"
        case .duration: duration(value)
        case .elevation: "\(number(value)) m"
        case .count: number(value)
        }
    }

    func date(_ date: Date, _ pattern: String = "d MMM yyyy") -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    func title(_ period: Period) -> String {
        switch period.granularity {
        case .week: "\(date(period.start, "d MMM"))–\(date(period.interval.end.addingTimeInterval(-1), "d MMM yyyy"))"
        case .month: date(period.start, "LLLL yyyy")
        case .year: date(period.start, "yyyy")
        }
    }

    func name(_ granularity: Granularity) -> String {
        switch granularity {
        case .week: self("Week", "Hafta")
        case .month: self("Month", "Ay")
        case .year: self("Year", "Yıl")
        }
    }

    func name(_ metric: Metric) -> String {
        switch metric {
        case .distance: self("Distance", "Mesafe")
        case .duration: self("Time", "Süre")
        case .elevation: self("Climb", "Tırmanış")
        case .count: self("Sessions", "Antrenman")
        }
    }

    func name(_ sport: Sport) -> String {
        switch sport {
        case .run: self("Run", "Koşu")
        case .ride: self("Ride", "Bisiklet")
        case .swim: self("Swim", "Yüzme")
        case .strength: self("Strength", "Kuvvet")
        case .multisport: self("Multisport", "Çoklu spor")
        case .walk: self("Walk", "Yürüyüş")
        case .yoga: self("Yoga", "Yoga")
        case .pilates: self("Pilates", "Pilates")
        case .dance: self("Dance", "Dans")
        case .other: self("Other", "Diğer")
        }
    }

    func name(_ kind: RecordKind) -> String {
        switch kind.measure {
        case .time(let metres):
            switch metres {
            case 21_098: self("Half marathon", "Yarı maraton")
            case 42_195: self("Marathon", "Maraton")
            case 1000...: kind.sport == .swim ? "\(number(Double(metres))) m" : "\(metres / 1000) km"
            default: "\(metres) m"
            }
        case .power(let seconds): self("Best \(length(seconds)) power", "En iyi \(length(seconds)) güç")
        case .distance: self("Longest distance", "En uzun mesafe")
        case .duration: self("Longest time", "En uzun süre")
        case .climb: self("Most climbing", "En çok tırmanış")
        }
    }

    func value(_ value: Double, of kind: RecordKind) -> String {
        switch kind.measure {
        case .time: Self.clock(value)
        case .power: "\(number(value)) W"
        case .distance: self.value(value, of: .distance)
        case .duration: duration(value)
        case .climb: self.value(value, of: .elevation)
        }
    }

    /// 5 s, 20 min, 1 h.
    func length(_ seconds: Int) -> String {
        switch seconds {
        case ..<60: "\(seconds) \(self("s", "sn"))"
        case ..<3600: "\(seconds / 60) \(self("min", "dk"))"
        default: "\(seconds / 3600) \(self("h", "sa"))"
        }
    }

    /// 4:03 or 1:50:41.
    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let tail = String(format: "%02d", total % 60)
        return total < 3600
            ? "\(total / 60):\(tail)" : "\(total / 3600):\(String(format: "%02d", total / 60 % 60)):\(tail)"
    }

    func form(_ state: Fitness.State) -> String {
        switch state {
        case .overreaching:
            self("Far more load than you are used to. Rest is what turns it into fitness.", "Alıştığından çok daha fazla yük. Bunu kondisyona çeviren şey dinlenmek.")
        case .building:
            self("Tired in a useful way. This is where fitness is built.", "Faydalı bir yorgunluk. Kondisyon burada kazanılır.")
        case .steady: self("In balance. You are keeping what you have.", "Dengede. Elindekini koruyorsun.")
        case .fresh: self("Rested and ready for a hard day or a race.", "Dinlenmiş; zor bir güne veya yarışa hazır.")
        case .detraining: self("Very rested. Fitness fades if this goes on.", "Çok dinlenmiş. Böyle sürerse kondisyon düşer.")
        }
    }
}
