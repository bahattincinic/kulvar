import AppIntents
import KulvarModel
import KulvarStats

// What Siri and Shortcuts can be told to choose from. The system reads these lists while the app is built, so they are
// written out here and not taken from the types they stand for.

enum SportChoice: String, AppEnum {
    case run, ride, swim, strength, multisport, walk, yoga, pilates, dance, other

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sport"
    static let caseDisplayRepresentations: [SportChoice: DisplayRepresentation] = [
        .run: "Run", .ride: "Ride", .swim: "Swim", .strength: "Strength", .multisport: "Multisport", .walk: "Walk",
        .yoga: "Yoga", .pilates: "Pilates", .dance: "Dance", .other: "Other",
    ]

    init(_ sport: Sport) { self = SportChoice(rawValue: sport.rawValue) ?? .other }
    var sport: Sport { Sport(rawValue: rawValue) ?? .other }
}

enum PeriodChoice: String, AppEnum {
    case thisWeek, lastWeek, thisMonth, lastMonth, thisYear, lastYear

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Period"
    static let caseDisplayRepresentations: [PeriodChoice: DisplayRepresentation] = [
        .thisWeek: "This week", .lastWeek: "Last week", .thisMonth: "This month", .lastMonth: "Last month",
        .thisYear: "This year", .lastYear: "Last year",
    ]

    func period(now: Date) -> Period {
        switch self {
        case .thisWeek: Period(.week, containing: now)
        case .lastWeek: Period(.week, containing: now).shifted(by: -1)
        case .thisMonth: Period(.month, containing: now)
        case .lastMonth: Period(.month, containing: now).shifted(by: -1)
        case .thisYear: Period(.year, containing: now)
        case .lastYear: Period(.year, containing: now).shifted(by: -1)
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .thisWeek: "This week"
        case .lastWeek: "Last week"
        case .thisMonth: "This month"
        case .lastMonth: "Last month"
        case .thisYear: "This year"
        case .lastYear: "Last year"
        }
    }
}

enum ScreenChoice: String, AppEnum {
    case overview, activities, volume, compare, form, recovery, records, plan

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Screen"
    static let caseDisplayRepresentations: [ScreenChoice: DisplayRepresentation] = [
        .overview: "Overview", .activities: "Activities", .volume: "Volume", .compare: "Compare", .form: "Form",
        .recovery: "Recovery", .records: "Records", .plan: "Plan",
    ]

    var destination: Destination { Destination(rawValue: rawValue) ?? .overview }
}
