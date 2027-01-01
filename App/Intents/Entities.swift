import AppIntents
import CoreSpotlight
import KulvarModel
import KulvarStats
import SwiftUI

/// An activity as Siri, Shortcuts and Spotlight know it.
struct ActivityEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static let defaultQuery = ActivityQuery()

    let id: Int
    @Property(title: "Name") var name: String
    @Property(title: "Sport") var sport: SportChoice
    @Property(title: "Start") var start: Date
    @Property(title: "Time") var duration: Measurement<UnitDuration>
    @Property(title: "Distance") var distance: Measurement<UnitLength>
    @Property(title: "Climb") var climb: Measurement<UnitLength>
    @Property(title: "Average heart rate") var heartRate: Double?
    @Property(title: "Place") var place: String?
    /// The day, distance and time in one line.
    private let summary: String

    init(_ activity: Activity) {
        id = Int(activity.id)
        summary = Self.summary(of: activity)
        name = activity.name
        sport = SportChoice(activity.sport)
        start = activity.start
        duration = Measurement(value: activity.duration, unit: .seconds)
        distance = Measurement(value: activity.distance, unit: .meters)
        climb = Measurement(value: activity.elevationGain, unit: .meters)
        heartRate = activity.averageHeartRate
        place = activity.locationName
    }

    private static func summary(of activity: Activity) -> String {
        [Format.shortDay(activity.localStart), activity.distance > 0 ? Format.distance(activity) : nil, Format.hours(activity.duration)]
            .compactMap(\.self).joined(separator: " · ")
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(summary)", image: .init(systemName: sport.sport.symbol))
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.displayName = name
        attributes.contentDescription = summary
        attributes.keywords = [String(localized: sport.sport.title), place].compactMap(\.self)
        attributes.startDate = start
        return attributes
    }
}

/// A race of the plan.
struct RaceEntity: IndexedEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Race"
    static let defaultQuery = RaceQuery()

    let id: UUID
    @Property(title: "Name") var title: String
    @Property(title: "Day") var day: Date
    @Property(title: "Sport") var sport: SportChoice
    @Property(title: "Place") var place: String
    private let summary: String

    init(_ race: Race) {
        id = race.id
        summary = [String(localized: race.kind.title), Format.shortDay(race.day)].joined(separator: " · ")
        title = race.title
        // Shortcuts reads days where the person is. A race is kept as a day without a time zone.
        let parts = Calendar.training.dateComponents([.year, .month, .day], from: race.day)
        day = Calendar(identifier: .gregorian).date(from: parts) ?? race.day
        sport = SportChoice(race.sport)
        place = race.place
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(summary)", image: .init(systemName: "flag.checkered"))
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let attributes = defaultAttributeSet
        attributes.displayName = title
        attributes.contentDescription = summary
        attributes.keywords = [String(localized: sport.sport.title), place].filter { !$0.isEmpty }
        return attributes
    }
}

// MARK: - On screen

/// What Siri reads when it is asked about what is on screen.
extension ActivityEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation { ProxyRepresentation { "\($0.name): \($0.summary)" } }
}

extension RaceEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation { ProxyRepresentation { "\($0.title): \($0.summary)" } }
}

extension View {
    /// Tells the system which activity or race a page is about, so that "this" means something to Siri.
    @ViewBuilder func shows<Entity: AppEntity>(_ type: Entity.Type, _ id: Entity.ID) -> some View {
        if #available(iOS 18.2, macOS 15.2, *) {
            userActivity("app.kulvar.page") { page in
                page.isEligibleForHandoff = false
                page.appEntityIdentifier = EntityIdentifier(for: type, identifier: id)
            }
        } else {
            self
        }
    }
}
