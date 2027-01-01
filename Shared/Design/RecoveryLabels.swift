import KulvarModel
import KulvarStats
import SwiftUI

extension RecoveryMeasure {
    var title: LocalizedStringResource {
        switch self {
        case .sleep: "Sleep"
        case .variability: "Heart rate variability"
        case .restingHeartRate: "Resting heart rate"
        case .steps: "Steps"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: "moon.zzz.fill"
        case .variability: "waveform.path.ecg"
        case .restingHeartRate: "heart.fill"
        case .steps: "shoeprints.fill"
        }
    }

    var color: Color {
        switch self {
        case .sleep: Theme.power
        case .variability: Theme.speed
        case .restingHeartRate: Theme.heart
        case .steps: Theme.good
        }
    }

    func format(_ value: Double) -> String {
        switch self {
        case .sleep: Format.hours(value)
        case .variability: String(localized: "\(Format.whole(value)) ms", comment: "Milliseconds")
        case .restingHeartRate: String(localized: "\(Format.whole(value)) bpm", comment: "Beats per minute")
        case .steps: Format.whole(value)
        }
    }

    /// What an axis counts in.
    var axisDivisor: Double { self == .sleep ? 3600 : 1 }

    /// In the middle of a sentence.
    fileprivate var inSentence: String {
        switch self {
        case .sleep: String(localized: "less sleep", comment: "Part of a list: 'with less sleep and a higher resting heart rate'")
        case .variability: String(localized: "lower heart rate variability", comment: "Part of a list: 'with less sleep and …'")
        case .restingHeartRate: String(localized: "a higher resting heart rate", comment: "Part of a list: 'with less sleep and …'")
        case .steps: ""
        }
    }
}

extension Recovery.Finding {
    var title: LocalizedStringResource {
        switch self {
        case .loadUpRestDown: "More training, less recovery"
        case .restDown: "Less recovery than usual"
        case .loadUpRestSteady: "More training, and you are coping"
        case .steady: "Your week looks like your usual"
        }
    }

    var sentence: String {
        switch self {
        case .loadUpRestDown(let load, let signs):
            String(
                localized:
                    "In the last 7 days your training load was \(Format.share(load)) above your four weeks before, with \(Self.list(signs)). An easy day may do more than a hard one."
            )
        case .restDown(let signs):
            String(localized: "The last 7 days came with \(Self.list(signs)) than in your four weeks before. Your training load rose little or not at all.")
        case .loadUpRestSteady(let load):
            String(localized: "In the last 7 days your training load was \(Format.share(load)) above your four weeks before. Nothing measured says that it is too much.")
        case .steady: String(localized: "Nothing your watch measured is far from your four weeks before, and your training load has not risen much.")
        }
    }

    private static func list(_ signs: [RecoveryMeasure]) -> String { signs.map(\.inSentence).formatted(.list(type: .and)) }
}

extension Recovery.Reading {
    /// How far a value is from what is usual, in words.
    func comparison(_ measure: RecoveryMeasure) -> String {
        guard let usual else { return String(localized: "Compared once there are 7 days") }
        let text = measure.format(usual)
        return switch standing {
        case .below: String(localized: "Below your usual \(text)")
        case .above: String(localized: "Above your usual \(text)")
        case .usual, nil: String(localized: "Your usual is \(text)")
        }
    }
}

extension LocalizedStringResource {
    // The same English words mean something else elsewhere in Kulvar.

    /// Of the body after training. A swimmer's arm has a recovery too.
    static var recovery: Self { Self("body.recovery", defaultValue: "Recovery", comment: "Of the body after training") }
    /// What a person weighs, not what they lift.
    static var bodyWeight: Self { Self("body.weight", defaultValue: "Weight", comment: "What a person weighs, not what they lift") }
}
